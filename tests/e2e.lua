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

-- which typing view: "typing" (Typing tab) or "lessons" (Lessons tab), T.s() / T.ls() in the child
local function S(which)
  return which == "lessons" and "T.ls()" or "T.s()"
end

-- the window has a fixed size: tab bar + state.h text rows, whatever happens in it
local fixed_height
local function sizes_ok(label, which)
  local s = q(("T.sizes(%q)"):format(which))
  fixed_height = fixed_height or s.win
  check(label .. ": window height fixed (tab bar + text rows)", s.win == fixed_height and s.win == s.h + 1, s)
  check(label .. ": buffer rows = max(window rows, content)", s.buflines == math.max(s.h, s.volt), s)
  local stale = q(("T.stale_extmarks(%s.buf)"):format(S(which)))
  check(label .. ": no stale extmarks", #stale == 0, stale)
  local w = q(("T.width(%q, 'mappings')"):format(which))
  check(label .. ": bottom row fits", w <= q "T.state.w_with_pad", w)
end

-- type the text of the current test line by line; wrong = every non-space char replaced by x
local function type_test(which, wrong)
  local s = S(which)
  to_normal()
  input "i"
  wait [[vim.api.nvim_get_mode().mode == "i"]]
  local lines = q(s .. ".default_lines")
  local words_row = q(s .. ".words_row")
  for i, line in ipairs(lines) do
    local text = wrong and line:gsub("%S", "x") or line
    -- one key at a time, like a person: nvim inserts queued keys as one change otherwise
    local row = words_row + i
    for j = 1, #text do
      local c = text:sub(j, j)
      input(c == "<" and "<lt>" or c)
      wait(("#vim.api.nvim_buf_get_lines(%s.buf, %d, %d, false)[1] >= %d"):format(s, row - 1, row, 2 + j))
    end
    if i < #lines then
      check(
        "cursor moves to line " .. (i + 1),
        wait(("vim.api.nvim_win_get_cursor(0)[1] == %d"):format(words_row + i + 1))
      )
    end
  end
end

-- type characters [from, to] of line i of the current test (insert mode, cursor in place)
local function type_chars(which, i, from, to)
  local s = S(which)
  local text = q(s .. ".default_lines")[i]
  local row = q(s .. ".words_row") + i
  for j = from, math.min(to, #text) do
    local c = text:sub(j, j)
    input(c == "<" and "<lt>" or c)
    wait(("#vim.api.nvim_buf_get_lines(%s.buf, %d, %d, false)[1] >= %d"):format(s, row - 1, row, 2 + j))
  end
end

local function type_step(wrong)
  type_test("lessons", wrong)
  return wait [[T.state.lesson.phase ~= "typing"]]
end

-------------------------------------------------------------------- Typing tab
q "vim.cmd 'Typr'"
check(":Typr opens the Typing tab", q "T.shown()" == "typing" and q "T.state.tab" == "typing")
check("one typr window (+ dim backdrop)", q "T.floats()" == 2, q "T.floats()")
check("tab bar: Typing active, 3 tabs", q("vim.wo[T.state.win].winbar"):find "TyprTabActive# 󰌌 Typing" ~= nil)
local hdr = q "T.section('typing', 'headerbtns')"
check("header: no Lessons button", hdr:find "Phrases" ~= nil and hdr:find "Lessons" == nil, hdr)
sizes_ok("open", "typing")

local row_before = q "T.s().words_row"
type_test("typing", false)
check("test saves test level stats", wait "T.state.data.times == 1")
check("results shown", q "T.s().finished == true and T.s().stats.rawpm > 0")
check("text row unchanged when the results appear", q "T.s().words_row" == row_before)
sizes_ok("results", "typing")
-- the first key of a test has no previous key: it must not be timed from 0 (= since nvim started)
local slowest =
  q "(function() local m = 0 for _, v in pairs(T.state.data.char_times) do m = math.max(m, v) end return m end)()"
check("per-key times are plausible (first key not timed from 0)", slowest < 5000, slowest)

to_normal()
input "<C-r>"
check("<C-r> after a test: new test", wait "T.s().finished == false and T.s().secs == 0")
input "6"
check("6 lines", wait "T.s().linecount == 6")
sizes_ok("6 lines", "typing")
input "s"
check("s toggles symbols", wait "T.state.config.symbols == true")
input "s"
input "p"
check("p -> phrases", wait "T.state.config.mode == 'phrases'")
input "p"
check("p -> words", wait "T.state.config.mode == 'words'")
input "3"
wait "T.s().linecount == 3"
input "l"
vim.wait(100)
check(
  "l does nothing in Typing (lessons have their own tab)",
  q "T.shown()" == "typing" and q "T.state.config.mode" == "words"
)

-------------------------------------------------------------------- pause / resume
to_normal()
input "<C-r>"
wait "T.s().lastchar == nil"
local lines = q "T.s().default_lines"
local t0 = vim.uv.hrtime()
input "i"
wait [[vim.api.nvim_get_mode().mode == "i"]]
type_chars("typing", 1, 1, 10)
to_normal()
input "<Tab>"
check("switching tab mid-test pauses it", wait "T.shown() == 'lessons_map'" and q "T.s().paused == true")
local secs_away = q "T.s().secs"
vim.wait(2500)
check("paused: the clock doesn't run while away", q "T.s().secs" == secs_away, { secs_away, q "T.s().secs" })
input "<S-Tab>"
check("back on Typing", wait "T.shown() == 'typing'")
input "i"
wait [[vim.api.nvim_get_mode().mode == "i"]]
local words_row = q "T.s().words_row"
check(
  "i resumes after the last typed character",
  vim.deep_equal(q "vim.api.nvim_win_get_cursor(0)", { words_row + 1, 12 }),
  q "vim.api.nvim_win_get_cursor(0)"
)
type_chars("typing", 1, 11, #lines[1])
check("unpaused by typing", q "T.s().paused == false")
for i = 2, #lines do
  wait(("vim.api.nvim_win_get_cursor(0)[1] == %d"):format(words_row + i))
  type_chars("typing", i, 1, #lines[i])
end
check("test finishes after resuming", wait "T.s().finished == true")
local elapsed = (vim.uv.hrtime() - t0) / 1e9
check("time away not counted", q "T.s().secs" <= elapsed - 2.5 + 1.5, { secs = q "T.s().secs", elapsed = elapsed })
check("full accuracy: typing continued in the right place", q "T.s().stats.accuracy" == 100, q "T.s().stats.accuracy")
local slowest_key =
  q "(function() local m = 0 for _, v in pairs(T.s().stats.char_times) do m = math.max(m, v) end return m end)()"
check("the time away isn't a key's time", slowest_key < 2000, slowest_key)
sizes_ok("after resume", "typing")

-------------------------------------------------------------------- tabs and commands
input "<Tab>"
check("<Tab> -> Lessons (map)", wait "T.shown() == 'lessons_map'" and q "T.state.tab" == "lessons")
check("tab bar: Lessons active", q("vim.wo[T.state.win].winbar"):find "TyprTabActive# 󰑴 Lessons" ~= nil)
input "<Tab>"
check("<Tab> -> Stats", wait "T.shown() == 'stats'" and q "T.floats()" == 2)
check("window height unchanged on Stats", q "vim.api.nvim_win_get_height(T.state.win)" == fixed_height)
input "K"
check("K -> Keystrokes sub-tab", wait "T.state.stats_view.tab == 'Keystrokes'")
input "m"
check("m toggles the activity months", wait "T.state.stats_view.months_toggled == true")
input "m"
input "<Tab>"
check("<Tab> -> back to Typing", wait "T.shown() == 'typing'")
input "<S-Tab>"
check("<S-Tab> -> Stats", wait "T.shown() == 'stats'")
input "<C-t>"
check("<C-t> -> next tab (not volt's buffer cycling)", wait "T.shown() == 'typing'")
q "vim.cmd 'TyprStats'"
check(":TyprStats while open -> Stats, no second window", q "T.shown()" == "stats" and q "T.floats()" == 2)
q "vim.cmd 'Typr'"
check(":Typr while open: default_tab = last -> stays on Stats", q "T.shown()" == "stats")
q "vim.cmd 'TyprLessons'"
check(":TyprLessons while open -> Lessons map", q "T.shown()" == "lessons_map")

-------------------------------------------------------------------- lesson map
local rows = q "T.map_rows()"
local function row_with(text)
  for _, r in pairs(rows) do
    if r.text:find(text, 1, true) then
      return r
    end
  end
end
check("map: summary 0/36 passed", row_with "0/36 passed" ~= nil)
check("map: unit headers", row_with "Home row" ~= nil and row_with "Symbols" ~= nil)
check("map: 36 lessons", row_with "36. Review: Symbols" ~= nil)
check("map: current lesson 1 selected", row_with("1. F J").selected and not row_with("2. D K").selected)
check("map: cursor on the selected lesson", q "vim.fn.getline('.') ~= nil" and q "T.state.lesson_map.selected" == 1)
input "j"
check("j selects lesson 2", wait "T.state.lesson_map.selected == 2")
input "j"
input "<CR>"
check(
  "Enter on a locked lesson: message, stays on the map",
  wait "T.state.lesson_map.message ~= nil" and q "T.shown()" == "lessons_map"
)
input "G"
check("G -> last lesson, window scrolled", wait "T.state.lesson_map.selected == 36" and q "vim.fn.line('w0')" > 1)
input "gg"
check("gg -> first lesson", wait "T.state.lesson_map.selected == 1")
input "<CR>"
check("Enter on lesson 1 -> typing view", wait "T.shown() == 'lessons_typing'" and q "T.state.tab" == "lessons")

-------------------------------------------------------------------- pass a lesson
check("starts at letters-1 drill", q "T.state.lesson.id == 'letters-1' and T.lessons.step() == 'drill'")
check(
  "drill: 1 line of f/j only",
  q "#T.ls().default_lines == 1 and not table.concat(T.ls().default_lines):find('[^fj ]')"
)
sizes_ok("lesson open", "lessons")
hdr = q "T.section('lessons', 'header')"
check("header: lesson, unit, step", hdr:find "Lesson 1/36" and hdr:find "Home row · F J" and hdr:find "New keys", hdr)
local keys = q "T.section('lessons', 'lessonkeys')"
check("keys row: f j as new keys", keys:find '"f", "exgreen"' and keys:find '"j", "exgreen"', keys)
check("keys row fits", q "T.width('lessons', 'lessonkeys')" <= q "T.state.w_with_pad")

local steps = {}
for n = 1, 4 do
  table.insert(steps, q "T.lessons.step()" .. ":" .. q "T.ls().linecount")
  check("step " .. n .. " finishes", type_step(false))
  if n < 4 then
    check("step " .. n .. ": step_done", q "T.state.lesson.phase" == "step_done")
    sizes_ok("after step " .. n, "lessons")
    check("hint: Next step", q("T.section('lessons', 'mappings')"):find "Next step" ~= nil)
    check("results labelled Step n/4", q("T.section('lessons', 'stats')"):find("Step " .. n .. "/4:", 1, true) ~= nil)
    to_normal()
    input "<CR>"
    check(
      "enter -> step " .. (n + 1),
      wait(("T.state.lesson.step_i == %d and T.state.lesson.phase == 'typing'"):format(n + 1))
    )
    check("insert mode after enter", wait [[vim.api.nvim_get_mode().mode == "i"]])
    sizes_ok("step " .. (n + 1), "lessons")
  end
end
check("steps and line counts", table.concat(steps, " ") == "drill:1 combos:2 words:2 test:3", steps)
check("lesson passed", q "T.state.lesson.phase == 'lesson_done' and T.state.lesson.outcome.passed")
sizes_ok("lesson done", "lessons")
check("hint: Next: D K", q("T.section('lessons', 'mappings')"):find "Next: D K" ~= nil)
local res = q "T.section('lessons', 'stats')"
check("lesson results box: Lesson, stars, Passed", res:find "Lesson:" and res:find "★" and res:find "Passed", res)

local saved =
  q [[require("typr.lessons.progress").load(T.state.config.lessons.filepath).curricula["layout:qwerty"].lessons]]
check("progress file: letters-1 passed, letters-2 unlocked", saved["letters-1"].passed and saved["letters-2"].unlocked)
check("stats: test level untouched by lessons (times still 2)", q "T.state.data.times" == 2)
check("stats: per key accuracy recorded", q "T.state.data.char_accuracy.f == 100")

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
check("hint: Retry", q("T.section('lessons', 'mappings')"):find "Retry" ~= nil)
check("misses recorded", (q "T.state.lesson.cs.lessons['letters-2'].key_misses.d" or 0) > 0)
to_normal()
input "<CR>"
check(
  "enter after fail -> same lesson, step 1",
  wait "T.state.lesson.id == 'letters-2' and T.state.lesson.step_i == 1 and T.state.lesson.phase == 'typing'"
)

-------------------------------------------------------------------- ctrl-r
to_normal()
local before = q "table.concat(T.ls().default_lines)"
input "<C-r>"
check(
  "ctrl-r while typing: new text, same step",
  wait "T.state.lesson.step_i == 1" and q "table.concat(T.ls().default_lines)" ~= before
)
type_step(false)
check("step 1 done", q "T.state.lesson.phase == 'step_done' and #T.state.lesson.results == 1")
to_normal()
input "<C-r>"
check(
  "ctrl-r after a step: same step again, result dropped",
  wait "T.state.lesson.step_i == 1 and T.state.lesson.phase == 'typing' and #T.state.lesson.results == 0"
)
sizes_ok("ctrl-r", "lessons")

-------------------------------------------------------------------- tabs keep the lesson, back to the map
to_normal()
input "i"
wait [[vim.api.nvim_get_mode().mode == "i"]]
type_chars("lessons", 1, 1, 5)
to_normal()
input "<Tab>"
check("switching tab mid-step pauses the lesson", wait "T.shown() == 'stats'" and q "T.ls().paused == true")
input "<S-Tab>"
wait "T.shown() == 'lessons_typing'"
input "i"
wait [[vim.api.nvim_get_mode().mode == "i"]]
type_chars("lessons", 1, 6, 999)
for i = 2, #q "T.ls().default_lines" do
  type_chars("lessons", i, 1, 999)
end
check("step finished after resuming", wait [[T.state.lesson.phase ~= "typing"]])
to_normal()
input "<Tab>"
check("<Tab> from a lesson -> Stats", wait "T.shown() == 'stats'")
input "<S-Tab>"
check(
  "back to Lessons: still in the lesson",
  wait "T.shown() == 'lessons_typing'" and q "T.state.lesson.phase" == "step_done"
)
input "L"
check("L -> map, attempt dropped", wait "T.shown() == 'lessons_map'" and q "T.state.lesson.phase" == "typing")
rows = q "T.map_rows()"
check("map: letters-1 passed with stars", row_with("1. F J").text:find "★" ~= nil)
check("map: 1/36 passed", row_with "1/36 passed" ~= nil)
check("map: current lesson 2 selected", row_with("2. D K").selected)
input "k"
input "<CR>"
check("replay letters-1 from the map", wait "T.shown() == 'lessons_typing' and T.state.lesson.id == 'letters-1'")
check("header shows best stars", q("T.section('lessons', 'header')"):find "★" ~= nil)
input "<BS>"
check("<BS> -> map", wait "T.shown() == 'lessons_map'")

-------------------------------------------------------------------- Stats: Lessons panel
input "<Tab>"
wait "T.shown() == 'stats'"
input "L"
check("L -> Lessons panel", wait "T.state.stats_view.tab == '󰑴 Lessons'")
local panel = q "T.render()"
check("panel: passed count", panel:find("Passed 1 / 36", 1, true) ~= nil, panel)
check(
  "panel: unit bars",
  panel:find("Home row", 1, true) and panel:find("1/5", 1, true) and panel:find("Symbols", 1, true)
)
check("panel: attempts (2: letters-1 pass, letters-2 fail)", panel:find("Attempts 2", 1, true) ~= nil)
check("panel: time in lessons recorded", panel:find("Time in lessons 0:00:00", 1, true) == nil)
check("panel: keys missed (letters-2 failed)", panel:find("Keys missed most none", 1, true) == nil)
check("panel: nothing left from a taller sub-tab", panel:find("Last 10", 1, true) == nil)
check("panel: no stale extmarks", #q "T.stale_extmarks(T.state.views.stats)" == 0)
check("window height unchanged on the panel", q "vim.api.nvim_win_get_height(T.state.win)" == fixed_height)
input "D"
check(
  "D -> Dashboard drawn in full again",
  wait "T.state.stats_view.tab ~= '󰑴 Lessons'" and q("T.render()"):find("Last 10", 1, true) ~= nil
)
input "L"
wait "T.state.stats_view.tab == '󰑴 Lessons'"
input "<S-Tab>"
check("back to the Lessons map", wait "T.shown() == 'lessons_map'")

-------------------------------------------------------------------- resize
q "(function() vim.o.lines = 30; vim.api.nvim_exec_autocmds('VimResized', {}) end)()"
check("resize: shorter window", wait "vim.api.nvim_win_get_height(T.state.win) == 25")
fixed_height = nil
sizes_ok("after resize (lessons view)", "lessons")
sizes_ok("after resize (typing view)", "typing")
q "(function() vim.o.lines = 40; vim.api.nvim_exec_autocmds('VimResized', {}) end)()"
check("resize back", wait "vim.api.nvim_win_get_height(T.state.win) == 35")
fixed_height = nil
sizes_ok("resized back", "typing")

-------------------------------------------------------------------- close / reopen
q "vim.cmd 'close'"
check(
  ":close -> all closed (window, backdrop, views)",
  wait "T.floats() == 0 and next(T.state.views) == nil and T.s().buf == nil and T.ls().buf == nil"
)
q "vim.cmd 'Typr'"
check("default_tab = last: reopens on Lessons, at the map", q "T.shown()" == "lessons_map")
input "<CR>"
wait "T.shown() == 'lessons_typing'"
type_step(false)
input "q"
check("q closes, attempt dropped", wait "T.floats() == 0 and T.state.lesson == nil")
q "vim.cmd 'TyprLessons'"
check("reopen: map, current lesson letters-2", q "T.shown()" == "lessons_map" and q "T.state.lesson.id" == "letters-2")
input "q"
wait "T.floats() == 0"
q "(function() T.state.config.default_tab = 'typing' end)()"
q "vim.cmd 'Typr'"
check("default_tab = typing", q "T.shown()" == "typing")
input "q"
wait "T.floats() == 0"

local errs = q "vim.v.errmsg"
check("no error messages", errs == "", errs)

print(fails == 0 and "ALL PASSED" or (fails .. " FAILED"))
vim.fn.jobstop(chan)
os.exit(fails == 0 and 0 or 1)
