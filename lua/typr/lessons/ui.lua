-- Lesson mode parts of the typr window. Lines are volt virt text: lists of { text, hl }.

local M = {}

local state = require "typr.state"
local voltui = require "volt.ui"

local step_names = { drill = "New keys", combos = "Combos", words = "Words", test = "Test" }

-- what a unit's earlier keys look like in the keys row
local kind_summary = { letters = "a-z", capitals = "A-Z", punctuation = ".,;:'\"?!-", numbers = "0-9" }

-- inner width of the boxes / rows, same as the rest of the typr window
local inner_w = function()
  return state.w - (state.xpad * 2) - 4
end

local lessons = function()
  return require "typr.lessons"
end

M.stars_text = function(n)
  return string.rep("★", n) .. string.rep("☆", 3 - n)
end

M.lesson_title = function(lesson)
  return lesson.review and lesson.title or (lesson.unit_title .. " · " .. lesson.title)
end

-------------------------------- header --------------------------------

-- content of the header box (one line, padded by the caller)
M.header = function()
  local s = lessons().ensure()
  local lesson = lessons().lesson()
  local step = lessons().step()
  local best = require("typr.lessons.progress").best_stars(s.cs, s.id)

  local line = {
    { "󰌌  Lesson " .. lesson.index .. "/" .. #s.curriculum.lessons, "exgreen" },
    { "  " .. M.lesson_title(lesson) },
  }

  if best > 0 then
    table.insert(line, { "  " .. M.stars_text(best), "exyellow" })
  end

  vim.list_extend(line, {
    { "_pad_" },
    { "Step " .. s.step_i .. "/" .. #lesson.steps .. " ", "exred" },
    { step_names[step] or step },
  })

  return line
end

-------------------------------- keys row --------------------------------

-- keys of the lesson's unit learned so far: new keys green, weak keys red (overall accuracy < 90%)
M.keys = function()
  if state.config.mode ~= "lessons" then
    return {}
  end

  lessons().ensure()
  local lesson = lessons().lesson()
  local textgen = require "typr.lessons.textgen"
  local accuracy = state.data.char_accuracy or {}

  local focus = {}
  for _, k in ipairs(lesson.review and lesson.review_keys or lesson.new_keys) do
    focus[k] = true
  end

  -- earlier units are summarised, the current unit's keys are listed
  local earlier, unit_keys, seen_kind = {}, {}, {}
  for _, k in ipairs(lesson.allowed) do
    local kind = textgen.classify(k)
    if kind == lesson.kind then
      table.insert(unit_keys, k)
    elseif not seen_kind[kind] then
      seen_kind[kind] = true
      table.insert(earlier, kind_summary[kind] or kind)
    end
  end

  local line = { { "Keys  ", "exred" } }

  if #earlier > 0 then
    table.insert(line, { table.concat(earlier, " ") .. "  ", "commentfg" })
  end

  for _, k in ipairs(unit_keys) do
    local hl = "normal"
    if focus[k] then
      hl = "exgreen"
    elseif accuracy[k] and accuracy[k] < 90 then
      hl = "exred"
    end
    table.insert(line, { k, hl })
    table.insert(line, { " " })
  end

  vim.list_extend(line, {
    { "_pad_" },
    { "■", "exgreen" },
    { lesson.review and " review  " or " new  ", "commentfg" },
    { "■", "exred" },
    { " weak", "commentfg" },
  })

  return { voltui.hpad(line, inner_w()), {} }
end

-------------------------------- results --------------------------------

-- label in front of the per-step results ("Results:" in normal tests)
M.results_label = function()
  local s = state.lesson
  local lesson = lessons().lesson()
  return "Step " .. s.step_i .. "/" .. #lesson.steps .. ":"
end

-- lesson results box, replaces the step results once the last step is done.
-- Same number of lines as the normal results (box + empty line).
M.lesson_results = function()
  local s = state.lesson
  local o = s.outcome
  local r = o.result

  local line = {
    { "Lesson:", "Added" },
    { "  " .. r.wpm .. " WPM" },
    { "   Accuracy " .. r.accuracy .. "%" },
    { "   " .. r.secs .. "s" },
    { "_pad_" },
  }

  if o.passed then
    table.insert(line, { M.stars_text(o.stars) .. " ", "exyellow" })
    table.insert(line, { " Passed ", "pmenusel" })
  else
    table.insert(line, { " Not passed ", "visual" })
  end

  if o.new_best and o.passed then
    table.insert(line, { " New best", "exgreen" })
  end

  local lines = { voltui.hpad(line, inner_w()) }
  voltui.border(lines)
  table.insert(lines, {})
  return lines
end

-------------------------------- hints --------------------------------

local function key(txt)
  return { " " .. txt .. " ", "visual" }
end

local function label(txt)
  return { " " .. txt .. "  ", "commentfg" }
end

-- bottom row: what the keys do right now
M.hints = function()
  local s = state.lesson
  if not s then
    return { {} }
  end

  if s.phase == "step_done" then
    return {
      {
        key "Enter",
        label "Next step",
        key "CTRL",
        { " " },
        key "R",
        label "Retry step",
        key "L",
        label "Lessons",
        key "q",
        label "Quit",
      },
    }
  end

  if s.phase == "lesson_done" then
    local o = s.outcome
    local line = {}

    if o.passed then
      local next_lesson = require("typr.lessons.curriculum").next(s.curriculum, s.id)
      table.insert(line, key "Enter")
      if next_lesson then
        table.insert(line, label("Next: " .. next_lesson.title))
      else
        table.insert(line, label "All lessons done!")
      end
    else
      local t = require("typr.lessons.progress").thresholds(state.config.lessons, lessons().lesson().kind)
      table.insert(line, { "Needs " .. t.min_accuracy .. "% & " .. t.min_wpm .. " WPM  ", "exred" })
      table.insert(line, key "Enter")
      table.insert(line, label "Retry")
    end

    vim.list_extend(line, { key "L", label "Lessons", key "q", label "Quit" })
    return { line }
  end

  return {
    {
      key "i",
      label "Start",
      key "CTRL",
      { " " },
      key "R",
      label "New text",
      key "L",
      label "Lessons",
      key "l",
      label "Leave",
      key "q",
      label "Quit",
    },
  }
end

-------------------------------- picker --------------------------------

-- entries for the lesson picker: { lesson, unlocked, label }
M.picker_items = function()
  local s = lessons().ensure()
  local progress = require "typr.lessons.progress"
  local lock = state.config.lessons.lock
  local items = {}

  for _, lesson in ipairs(s.curriculum.lessons) do
    local entry = s.cs.lessons[lesson.id]
    local unlocked = progress.is_unlocked(s.cs, s.curriculum, lesson.id, lock)

    local icon = "  "
    if lesson.id == s.cs.current then
      icon = "▶ "
    elseif entry and entry.passed then
      icon = "✓ "
    elseif not unlocked then
      icon = "🔒"
    end

    local best = progress.best_stars(s.cs, lesson.id)
    local stars = best > 0 and M.stars_text(best) or "   "

    table.insert(items, {
      lesson = lesson,
      unlocked = unlocked,
      label = ("%s %s %2d. %s"):format(icon, stars, lesson.index, M.lesson_title(lesson)),
    })
  end

  return items
end

M.pick = function()
  local items = M.picker_items()

  vim.ui.select(items, {
    prompt = "Typr lessons",
    format_item = function(item)
      return item.label
    end,
  }, function(item)
    if not item then
      return
    end

    if not item.unlocked then
      vim.notify("typr: pass the previous lessons to unlock " .. M.lesson_title(item.lesson), vim.log.levels.WARN)
      return
    end

    if require("typr").typing_session().buf and vim.api.nvim_win_is_valid(state.win) then
      vim.api.nvim_set_current_win(state.win)
    end
    lessons().start(item.lesson.id)
  end)
end

return M
