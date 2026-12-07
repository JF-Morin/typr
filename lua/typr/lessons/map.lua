-- The lesson map: first view of the Lessons tab. Units and their lessons with status, best
-- stars and results; j / k select a lesson, <CR> starts it in the tab's typing view.

local M = {}

local api = vim.api
local state = require "typr.state"
local volt = require "volt"
local voltstate = require "volt.state"
local voltui = require "volt.ui"

local icons = { current = "", passed = "", locked = "", open = " " }

local lessons = function()
  return require "typr.lessons"
end

local progress = function()
  return require "typr.lessons.progress"
end

-- state.lesson_map = { selected = lesson index, message = text shown in the hint row or nil,
--                      rows = { [row in the list section] = lesson index } }
local function ms()
  state.lesson_map = state.lesson_map or { selected = 1, rows = {} }
  return state.lesson_map
end

local function key(txt)
  return { " " .. txt .. " ", "visual" }
end

local function label(txt)
  return { " " .. txt .. "  ", "commentfg" }
end

-------------------------------- sections --------------------------------

local function summary()
  local s = lessons().ensure()
  local total = #s.curriculum.lessons
  local passed, stars = 0, 0

  for _, lesson in ipairs(s.curriculum.lessons) do
    local entry = s.cs.lessons[lesson.id]
    if entry and entry.passed then
      passed = passed + 1
    end
    stars = stars + progress().best_stars(s.cs, lesson.id)
  end

  local title = {
    { "󰑴  Lessons", "exgreen" },
    { "  " .. s.curriculum.key, "commentfg" },
    { "_pad_" },
    { passed .. "/" .. total .. " passed   " },
    { "★ " .. stars .. "/" .. (3 * total), "exyellow" },
  }

  local hints = { key "j/k", label "Move", key "Enter", label "Start", key "q", label "Quit" }
  if ms().message then
    table.insert(hints, { ms().message, "exred" })
  end

  return { voltui.hpad(title, state.w_with_pad), hints, {} }
end

local function list()
  local s = lessons().ensure()
  local lock = state.config.lessons.lock
  local lines = {}
  ms().rows = {}

  for _, unit in ipairs(s.curriculum.units) do
    local unit_passed = 0
    for _, lesson in ipairs(unit.lessons) do
      local entry = s.cs.lessons[lesson.id]
      if entry and entry.passed then
        unit_passed = unit_passed + 1
      end
    end

    table.insert(
      lines,
      voltui.hpad({
        { unit.title, "exred" },
        { "_pad_" },
        { unit_passed .. "/" .. #unit.lessons, "commentfg" },
      }, state.w_with_pad)
    )

    for _, lesson in ipairs(unit.lessons) do
      local entry = s.cs.lessons[lesson.id]
      local unlocked = progress().is_unlocked(s.cs, s.curriculum, lesson.id, lock)

      local icon, icon_hl = icons.open, "normal"
      if lesson.id == s.cs.current then
        icon, icon_hl = icons.current, "exgreen"
      elseif entry and entry.passed then
        icon, icon_hl = icons.passed, "exgreen"
      elseif not unlocked then
        icon, icon_hl = icons.locked, "commentfg"
      end

      local best = progress().best_stars(s.cs, lesson.id)
      local result = ""
      if entry and entry.best then
        result = entry.best.wpm .. " WPM  " .. entry.best.accuracy .. "%"
      end

      local line = {
        { "  " .. icon .. "  ", icon_hl },
        { best > 0 and require("typr.lessons.ui").stars_text(best) or "   ", "exyellow" },
        { ("  %2d. %s"):format(lesson.index, lesson.title), unlocked and "normal" or "commentfg" },
        { "_pad_" },
        { result, "commentfg" },
      }

      -- the selected row: one highlight for the whole row
      if lesson.index == ms().selected then
        for _, chunk in ipairs(line) do
          chunk[2] = "visual"
        end
      end

      table.insert(lines, voltui.hpad(line, state.w_with_pad))
      ms().rows[#lines] = lesson.index
    end
  end

  return lines
end

M.layout = {
  { name = "summary", lines = summary },
  { name = "list", lines = list },
}

-------------------------------- view --------------------------------

-- buffer rows: the window's height, more when the list is taller (the window scrolls)
local function set_lines(buf)
  local h = math.max(state.h, voltstate[buf].h)
  vim.bo[buf].modifiable = true
  volt.set_empty_lines(buf, h, state.w_with_pad)
  vim.bo[buf].modifiable = false
  -- extmarks of rows that no longer exist would pile up on the last row; redrawn next
  api.nvim_buf_clear_namespace(buf, state.ns, 0, -1)
end

local function list_row(buf)
  for _, section in ipairs(voltstate[buf].layout) do
    if section.name == "list" then
      return section.row
    end
  end
  return 0
end

-- move the cursor to the selected lesson (the window scrolls to it)
local function follow(buf)
  if not (state.win and api.nvim_win_is_valid(state.win) and api.nvim_win_get_buf(state.win) == buf) then
    return
  end
  for row, index in pairs(ms().rows) do
    if index == ms().selected then
      api.nvim_win_set_cursor(state.win, { list_row(buf) + row, 0 })
      return
    end
  end
end

local function select(buf, index)
  local count = #lessons().ensure().curriculum.lessons
  ms().selected = math.max(1, math.min(count, index))
  ms().message = nil
  volt.redraw(buf, "all")
  follow(buf)
end

local function start_selected(buf)
  local s = lessons().ensure()
  local lesson = s.curriculum.lessons[ms().selected]

  if not progress().is_unlocked(s.cs, s.curriculum, lesson.id, state.config.lessons.lock) then
    ms().message = "Pass the previous lessons first"
    volt.redraw(buf, "summary")
    return
  end

  lessons().start(lesson.id)
end

M.create_view = function()
  local buf = api.nvim_create_buf(false, true)

  volt.gen_data { { buf = buf, layout = M.layout, xpad = state.xpad, ns = state.ns } }
  volt.run(buf, { h = math.max(state.h, voltstate[buf].h), w = state.w_with_pad })
  vim.bo[buf].filetype = "typrlessons"

  local map = function(keys, fn)
    for _, k in ipairs(keys) do
      vim.keymap.set("n", k, fn, { buffer = buf })
    end
  end

  map({ "j", "<Down>" }, function()
    select(buf, ms().selected + 1)
  end)
  map({ "k", "<Up>" }, function()
    select(buf, ms().selected - 1)
  end)
  map({ "gg" }, function()
    select(buf, 1)
  end)
  map({ "G" }, function()
    select(buf, #lessons().ensure().curriculum.lessons)
  end)
  map({ "<CR>" }, function()
    start_selected(buf)
  end)

  return buf
end

-- shown: latest progress, the current lesson selected
M.refresh = function(buf)
  local s = lessons().ensure()
  ms().selected = s.curriculum.by_id[s.cs.current].index
  ms().message = nil

  volt.gen_data { { buf = buf, layout = M.layout, xpad = state.xpad, ns = state.ns } }
  set_lines(buf)
  volt.redraw(buf, "all")
  follow(buf)
end

return M
