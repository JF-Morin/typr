-- End to end test: drives an embedded nvim running typr over rpc, typing like a keyboard.
-- run from the repo root: VOLT_PATH=/path/to/volt nvim --headless -u NONE -l tests/e2e.lua <tmpdir>
-- VOLT_PATH defaults to lazy.nvim's install dir (stdpath("data")/lazy/volt).
local tmpdir = arg[1]
local here = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h")
local root = vim.fn.fnamemodify(here, ":h")
local volt = vim.env.VOLT_PATH or (vim.fn.stdpath "data" .. "/lazy/volt")

local chan = vim.fn.jobstart({
  "nvim",
  "--embed",
  "--headless",
  "-u",
  "NONE",
  "-i",
  "NONE",
  "--cmd",
  "set rtp+=" .. root .. "," .. volt,
  "-c",
  "luafile " .. here .. "/e2e_child.lua",
}, { rpc = true, env = { TYPR_TEST_DIR = tmpdir } })

local fails = 0
local function check(name, cond, extra)
  print((cond and "PASS " or "FAIL ") .. name .. ((not cond and extra ~= nil) and ("  " .. vim.inspect(extra)) or ""))
  if not cond then
    fails = fails + 1
  end
end

local function q(expr)
  return vim.rpcrequest(chan, "nvim_exec_lua", "return " .. expr, {})
end
local function input(keys)
  vim.rpcrequest(chan, "nvim_input", keys)
end
local function wait(expr, ms)
  return vim.wait(ms or 2000, function()
    return q(expr)
  end, 10)
end
local function mode()
  return vim.rpcrequest(chan, "nvim_get_mode").mode
end
-- <Esc> in typr's normal mode closes the window: only send it from insert mode
local function to_normal()
  if mode():sub(1, 1) == "i" then
    input "<Esc>"
    wait [[vim.api.nvim_get_mode().mode == "n"]]
  end
end

-- the window has a fixed size: tab bar + state.h text rows, whatever happens in it
local fixed_height
local function sizes_ok(label)
  local s = q "T.sizes()"
  fixed_height = fixed_height or s.win
  check(label .. ": window height fixed (tab bar + text rows)", s.win == fixed_height and s.win == s.h + 1, s)
  check(label .. ": buffer rows = max(window rows, content)", s.buflines == math.max(s.h, s.volt), s)
  local stale = q "T.stale_extmarks()"
  check(label .. ": no stale extmarks", #stale == 0, stale)
  check(label .. ": bottom row fits", q "T.width('mappings')" <= q "T.state.w_with_pad", q "T.width('mappings')")
end

-- type the text of the current test line by line; wrong = every non-space char replaced by x
local function type_test(wrong)
  to_normal()
  input "i"
  wait [[vim.api.nvim_get_mode().mode == "i"]]
  local lines = q "T.s().default_lines"
  local words_row = q "T.s().words_row"
  for i, line in ipairs(lines) do
    local text = wrong and line:gsub("%S", "x") or line
    -- one key at a time, like a person: nvim inserts queued keys as one change otherwise
    local row = words_row + i
    for j = 1, #text do
      local c = text:sub(j, j)
      input(c == "<" and "<lt>" or c)
      wait(("#vim.api.nvim_buf_get_lines(T.s().buf, %d, %d, false)[1] >= %d"):format(row - 1, row, 2 + j))
    end
    if i < #lines then
      check(
        "cursor moves to line " .. (i + 1),
        wait(("vim.api.nvim_win_get_cursor(0)[1] == %d"):format(words_row + i + 1))
      )
    end
  end
end

local function type_step(wrong)
  type_test(wrong)
  return wait [[T.state.lesson.phase ~= "typing"]]
end

-------------------------------------------------------------------- open
q "vim.cmd 'TyprLessons'"
check(":TyprLessons opens the window in lessons mode", q "T.s().buf ~= nil and T.state.config.mode == 'lessons'")
check("starts at letters-1 drill", q "T.state.lesson.id == 'letters-1' and T.lessons.step() == 'drill'")
check(
  "drill: 1 line of f/j only",
  q "#T.s().default_lines == 1 and not table.concat(T.s().default_lines):find('[^fj ]')"
)
sizes_ok "open"
local hdr = q "T.ui('headerbtns')"
local keys = q "T.ui('lessonkeys')"
check("keys row: f j as new keys", keys:find '"f", "exgreen"' and keys:find '"j", "exgreen"' and keys:find "new", keys)
check("keys row fits", q "T.width('lessonkeys')" <= q "T.state.w_with_pad", q "T.width('lessonkeys')")
check("header: lesson, unit, step", hdr:find "Lesson 1/36" and hdr:find "Home row · F J" and hdr:find "New keys", hdr)

-------------------------------------------------------------------- pass a lesson
local steps = {}
for n = 1, 4 do
  table.insert(steps, q "T.lessons.step()" .. ":" .. q "T.s().linecount")
  check("step " .. n .. " finishes", type_step(false))
  if n < 4 then
    check("step " .. n .. ": step_done", q "T.state.lesson.phase" == "step_done")
    sizes_ok("after step " .. n)
    check("hint: Next step", q("T.ui('mappings')"):find "Next step" ~= nil)
    check("results labelled Step n/4", q("T.ui('stats')"):find("Step " .. n .. "/4:", 1, true) ~= nil)
    to_normal()
    input "<CR>"
    check(
      "enter -> step " .. (n + 1),
      wait(("T.state.lesson.step_i == %d and T.state.lesson.phase == 'typing'"):format(n + 1))
    )
    check("insert mode after enter", wait [[vim.api.nvim_get_mode().mode == "i"]])
    sizes_ok("step " .. (n + 1))
  end
end
check("steps and line counts", table.concat(steps, " ") == "drill:1 combos:2 words:2 test:3", steps)
check(
  "lesson passed",
  q "T.state.lesson.phase == 'lesson_done' and T.state.lesson.outcome.passed",
  q "T.state.lesson.outcome"
)
check("4 step results", q "#T.state.lesson.results" == 4)
sizes_ok "lesson done"
check("hint: Next: D K", q("T.ui('mappings')"):find "Next: D K" ~= nil, q "T.ui('mappings')")
local res = q "T.ui('stats')"
check("lesson results box: Lesson, stars, Passed", res:find "Lesson:" and res:find "★" and res:find "Passed", res)

local saved =
  q [[require("typr.lessons.progress").load(T.state.config.lessons.filepath).curricula["layout:qwerty"].lessons]]
check("progress file: letters-1 passed, letters-2 unlocked", saved["letters-1"].passed and saved["letters-2"].unlocked)
check("stats: test level untouched (times 0)", q "T.state.data.times" == 0)
check(
  "stats: per key accuracy recorded",
  q "T.state.data.char_accuracy.f == 100 and T.state.data.char_accuracy_counts.f == 4",
  q "T.state.data.char_accuracy_counts"
)

-------------------------------------------------------------------- fail a lesson
to_normal()
input "<CR>"
check("enter -> letters-2", wait "T.state.lesson.id == 'letters-2' and T.state.lesson.step_i == 1")
for n = 1, 4 do
  type_step(true)
  if n < 4 then
    to_normal()
    input "<CR>"
    wait(("T.state.lesson.step_i == %d"):format(n + 1))
  end
end
check("letters-2 failed", q "T.state.lesson.phase == 'lesson_done' and not T.state.lesson.outcome.passed")
check("hint: Retry", q("T.ui('mappings')"):find "Retry" ~= nil)
check("misses recorded", (q "T.state.lesson.cs.lessons['letters-2'].key_misses.d" or 0) > 0)
to_normal()
input "<CR>"
check(
  "enter after fail -> same lesson, step 1",
  wait "T.state.lesson.id == 'letters-2' and T.state.lesson.step_i == 1 and T.state.lesson.phase == 'typing'"
)
sizes_ok "retry lesson"

-------------------------------------------------------------------- ctrl-r
to_normal()
local before = q "table.concat(T.s().default_lines)"
input "<C-r>"
check(
  "ctrl-r while typing: new text, same step",
  wait "T.state.lesson.step_i == 1" and q "table.concat(T.s().default_lines)" ~= before
)
type_step(false)
check("step 1 done", q "T.state.lesson.phase == 'step_done' and #T.state.lesson.results == 1")
to_normal()
input "<C-r>"
check(
  "ctrl-r after a step: same step again, result dropped",
  wait "T.state.lesson.step_i == 1 and T.state.lesson.phase == 'typing' and #T.state.lesson.results == 0"
)
sizes_ok "ctrl-r"

-------------------------------------------------------------------- mode switches
to_normal()
input "s"
input "9"
vim.wait(100)
check(
  "s and 9 ignored in lessons mode",
  q "T.state.config.symbols == false and T.s().linecount == 1 and T.state.config.mode == 'lessons'"
)
input "l"
check(
  "l -> words mode, 2 lines",
  wait "T.state.config.mode == 'words' and T.s().linecount == 2 and T.state.lesson == nil"
)
sizes_ok "words mode"
check("words header has Lessons button", q("T.ui('headerbtns')"):find "Lessons" ~= nil)
input "6"
check("lines buttons work again", wait "T.s().linecount == 6")
sizes_ok "6 lines"
input "l"
check(
  "l -> lessons again, at letters-2",
  wait "T.state.config.mode == 'lessons' and T.state.lesson.id == 'letters-2' and T.state.lesson.step_i == 1"
)
sizes_ok "back in lessons"
input "p"
check(
  "p from lessons -> phrases, 6 lines restored",
  wait "T.state.config.mode == 'phrases' and T.state.lesson == nil and T.s().linecount == 6"
)
input "p"
check("p again -> words", wait "T.state.config.mode == 'words'")

-- a normal test still saves full stats
type_test(false)
check("words test saves test level stats", wait "T.state.data.times == 1")
-- the first key of a test has no previous key: it must not be timed from 0 (= since nvim started)
local slowest =
  q "(function() local m = 0 for _, v in pairs(T.state.data.char_times) do m = math.max(m, v) end return m end)()"
check("per-key times are plausible (first key not timed from 0)", slowest < 5000, slowest)

-------------------------------------------------------------------- picker
input "l"
check("lessons again", wait "T.state.config.mode == 'lessons'")
q "(function() T.choice = nil end)()"
input "L"
check("picker lists 36 lessons", wait "T.picked ~= nil and #T.picked == 36")
local picked = q "T.picked"
check("picker: letters-1 passed with stars", picked[1]:find "✓" and picked[1]:find "★", picked[1])
check("picker: letters-2 current", picked[2]:find "▶" ~= nil, picked[2])
check("picker: letters-3 locked", picked[3]:find "🔒" ~= nil, picked[3])
q "(function() T.choice = 3; T.notified = nil end)()"
input "L"
check(
  "choosing a locked lesson: warning, no change",
  wait "T.notified ~= nil" and q "T.state.lesson.id" == "letters-2",
  q "T.notified"
)
q "(function() T.choice = 1 end)()"
input "L"
check("choosing letters-1 starts it", wait "T.state.lesson.id == 'letters-1' and T.state.lesson.step_i == 1")
check("header shows best stars", q("T.ui('headerbtns')"):find "★" ~= nil)
sizes_ok "picked lesson"
input "l"
check(
  "leave lessons: keys row gone",
  wait "T.state.config.mode == 'words'" and q "#require('typr.ui').lessonkeys()" == 0
)
sizes_ok "left lessons (layout shrank)"

-------------------------------------------------------------------- one window, tabs
check("one typr window (+ dim backdrop)", q "T.floats()" == 2, q "T.floats()")
check(
  "tab bar shows Typing active",
  q "T.state.tab" == "typing" and q("vim.wo[T.state.win].winbar"):find "TyprTabActive# 󰌌 Typing" ~= nil
)
to_normal()
input "<Tab>"
check(
  "<Tab> -> Stats in the same window",
  wait "T.shown() == 'stats'" and q "T.state.tab" == "stats" and q "T.floats()" == 2
)
check("tab bar shows Stats active", q("vim.wo[T.state.win].winbar"):find "TyprTabActive# 󰄨 Stats" ~= nil)
check("window height unchanged on Stats", q "vim.api.nvim_win_get_height(T.state.win)" == fixed_height)
input "K"
check("K -> Keystrokes sub-tab", wait "T.state.stats_view.tab == 'Keystrokes'")
input "m"
check("m toggles the activity months", wait "T.state.stats_view.months_toggled == true")
input "m"
input "<S-Tab>"
check("<S-Tab> -> back to Typing", wait "T.shown() == 'typing'")
input "<C-t>"
check("<C-t> -> next tab (not volt's buffer cycling)", wait "T.shown() == 'stats'")
q "vim.cmd 'Typr'"
check(
  ":Typr while open: default_tab = last -> stays on Stats, no second window",
  q "T.shown()" == "stats" and q "T.floats()" == 2
)
q "vim.cmd 'TyprLessons'"
check(
  ":TyprLessons while open -> Typing tab in lessons mode",
  q "T.shown()" == "typing" and q "T.state.config.mode" == "lessons"
)
q "vim.cmd 'TyprStats'"
check(":TyprStats while open -> Stats", q "T.shown()" == "stats")
q "vim.cmd 'Typr'"
check("results in the centered layout: text doesn't move when results show", q "T.s().pad" >= 0)

-- typing view: the text stays at the same row when the results appear
q "require('typr.window').show('typing')"
q "require('typr.lessons').leave()"
local row_before = q "T.s().words_row"
type_test(false)
check("results shown", wait "T.s().finished == true and T.s().stats.rawpm > 0")
check(
  "text row unchanged after the results appear",
  q "T.s().words_row" == row_before,
  { row_before, q "T.s().words_row" }
)
sizes_ok "results in fixed window"

-- terminal resize: window follows, a test not started is re-centered
q "require('typr.api').restart()"
q "(function() vim.o.lines = 30; vim.api.nvim_exec_autocmds('VimResized', {}) end)()"
check(
  "resize: shorter window",
  wait "vim.api.nvim_win_get_height(T.state.win) == 25",
  q "vim.api.nvim_win_get_height(T.state.win)"
)
check(
  "resize: content re-centered",
  q "T.s().pad" < 11 and q "T.sizes().buflines" == math.max(q "T.state.h", q "T.sizes().volt"),
  q "T.s().pad"
)
fixed_height = nil
sizes_ok "after resize"
q "(function() vim.o.lines = 40; vim.api.nvim_exec_autocmds('VimResized', {}) end)()"
check("resize back", wait "vim.api.nvim_win_get_height(T.state.win) == 35")
fixed_height = nil
sizes_ok "resized back"

-- :q on the window closes everything
q "vim.cmd 'close'"
check(
  ":close -> all closed (window, backdrop, views)",
  wait "T.floats() == 0 and next(T.state.views) == nil and T.s().buf == nil"
)
q "vim.cmd 'Typr'"
check("default_tab = last: reopens on Typing (last shown)", q "T.shown()" == "typing")
input "<Tab>"
wait "T.shown() == 'stats'"
input "q"
check("q closes from Stats", wait "T.floats() == 0")
q "vim.cmd 'Typr'"
check("default_tab = last: reopens on Stats", q "T.shown()" == "stats")
input "q"
wait "T.floats() == 0"
q "(function() T.state.config.default_tab = 'typing' end)()"
q "vim.cmd 'Typr'"
check("default_tab = typing", q "T.shown()" == "typing")
input "q"
wait "T.floats() == 0"
q "(function() T.state.config.default_tab = 'last' end)()"
fixed_height = nil

-------------------------------------------------------------------- close / reopen
q "vim.cmd 'TyprLessons'"
check("TyprLessons opens on the current lesson", q "T.shown()" == "typing" and q "T.state.lesson.id" == "letters-2")
type_step(false)
check("a step done", q "T.state.lesson.phase" == "step_done")
input "q"
check("closed, attempt dropped", wait "T.s().buf == nil and T.state.lesson == nil")
q "vim.cmd 'TyprLessons'"
check(
  "reopen in lessons mode at letters-2 step 1",
  q "T.s().buf ~= nil and T.state.lesson.id == 'letters-2' and T.state.lesson.step_i == 1"
)
sizes_ok "reopen"

local errs = q "vim.v.errmsg"
check("no error messages", errs == "", errs)

print(fails == 0 and "ALL PASSED" or (fails .. " FAILED"))
vim.fn.jobstop(chan)
os.exit(fails == 0 and 0 or 1)
