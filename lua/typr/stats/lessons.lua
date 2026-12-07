-- Stats tab, Lessons panel: progress of the current curriculum (lessons.order + kblayout).

local state = require "typr.state"
local voltui = require "volt.ui"

local function hms(secs)
  secs = math.floor(secs)
  return string.format("%d:%02d:%02d", math.floor(secs / 3600), math.floor(secs % 3600 / 60), secs % 60)
end

local function pad_right(str, w)
  return str .. string.rep(" ", math.max(0, w - vim.fn.strwidth(str)))
end

return function()
  local lessons = require "typr.lessons"
  local progress = require "typr.lessons.progress"
  local lessons_ui = require "typr.lessons.ui"

  local s = lessons.ensure()
  local curriculum, cs = s.curriculum, s.cs
  local w = state.w_with_pad

  local passed, stars, attempts, secs = 0, 0, 0, 0
  local misses = {}

  for _, lesson in ipairs(curriculum.lessons) do
    local entry = cs.lessons[lesson.id]
    if entry then
      passed = passed + (entry.passed and 1 or 0)
      attempts = attempts + (entry.attempts or 0)
      secs = secs + (entry.total_secs or 0)
      for k, n in pairs(entry.key_misses or {}) do
        misses[k] = (misses[k] or 0) + n
      end
    end
    stars = stars + progress.best_stars(cs, lesson.id)
  end

  local current = curriculum.by_id[cs.current]
  local lines = {
    { { "󰑴  Lessons", "exgreen" }, { "  " .. curriculum.key, "commentfg" } },
    {},
  }

  -- summary box
  local summary = {
    voltui.hpad({
      { "Passed " },
      { passed .. " / " .. #curriculum.lessons, "exgreen" },
      { "     Stars " },
      { "★ " .. stars .. " / " .. (3 * #curriculum.lessons), "exyellow" },
      { "_pad_" },
      { "Current: ", "commentfg" },
      { lessons_ui.lesson_title(current) },
    }, w - 4),
  }
  voltui.border(summary)
  vim.list_extend(lines, summary)
  table.insert(lines, {})

  -- one bar per unit
  local title_w, bar_w = 14, w - 14 - 9 - 10
  for _, unit in ipairs(curriculum.units) do
    local unit_passed, unit_stars = 0, 0
    for _, lesson in ipairs(unit.lessons) do
      local entry = cs.lessons[lesson.id]
      unit_passed = unit_passed + ((entry and entry.passed) and 1 or 0)
      unit_stars = unit_stars + progress.best_stars(cs, lesson.id)
    end

    local line = { { pad_right(unit.title, title_w) } }
    vim.list_extend(
      line,
      voltui.progressbar {
        w = bar_w,
        val = unit_passed / #unit.lessons * 100,
        icon = { on = "█", off = "░" },
        hl = { on = "exgreen", off = "linenr" },
      }
    )
    table.insert(line, { ("%5s  "):format(unit_passed .. "/" .. #unit.lessons) })
    table.insert(line, {
      unit_stars > 0 and ("★ %d/%d"):format(unit_stars, 3 * #unit.lessons) or "",
      "exyellow",
    })
    table.insert(lines, line)
  end

  table.insert(lines, {})
  table.insert(lines, {
    { "Attempts ", "commentfg" },
    { tostring(attempts) },
    { "   Time in lessons ", "commentfg" },
    { hms(secs) },
  })

  -- keys missed most, from the last attempt of each lesson
  local keys = {}
  for k, n in pairs(misses) do
    table.insert(keys, { k, n })
  end
  table.sort(keys, function(a, b)
    if a[2] ~= b[2] then
      return a[2] > b[2]
    end
    return a[1] < b[1]
  end)

  local worst = {}
  for i = 1, math.min(5, #keys) do
    table.insert(worst, keys[i][1])
  end

  table.insert(lines, {
    { "Keys missed most ", "commentfg" },
    { #worst > 0 and table.concat(worst, " ") or "none yet", #worst > 0 and "exred" or "commentfg" },
    { "  (last attempt of each lesson)", "commentfg" },
  })

  return lines
end
