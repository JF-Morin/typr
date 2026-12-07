local M = {}
local state = require "typr.state"
local voltui = require "volt.ui"
local session = require "typr.session"

local config_mode = function()
  return state.config.mode
end

-- section renderers are called by volt with the buffer; each finds its typing session
M.words = function(buf)
  return session.get(buf).ui_lines
end

M.headerbtns = function(buf)
  local config = state.config
  local linecount = session.get(buf).linecount

  local line = config.mode == "lessons" and require("typr.lessons.ui").header() or {
    { " Symbols ", config.symbols and "exgreen" or "normal" },
    { "  Numbers ", config.numbers and "exgreen" or "normal" },
    { "  Random ", config.random and "exgreen" or "normal" },
    { "  Phrases ", config.mode == 'phrases' and "exgreen" or "normal" },
    { " 󰌌 Lessons ", "normal" },
    { "_pad_" },
    { "Lines ", "exred" },
    { " 3 *", linecount == 3 and "" or "commentfg" },
    { " 6 *", linecount == 6 and "" or "commentfg" },
    { " 9", linecount == 9 and "" or "commentfg" },
  }

  -- 4 = border charw+pad 2 and 2 on both sides
  local lines = { voltui.hpad(line, state.w - (state.xpad * 2) - 4 ) }
  voltui.border(lines)
  return lines
end

M.stats = function(buf)
  local s = session.get(buf)
  local stats = s.stats

  if s.secs == 0 then
    return { {}, {} }
  end

  if stats.rawpm == 0 then
    return {
      { { string.rep(" ", (state.w_with_pad / 2) - 3) }, { "  " .. s.secs .. "s  " } },
    }
  end

  local lessons_mode = config_mode() == "lessons" and state.lesson

  -- lessons: the last step shows the whole lesson's result
  if lessons_mode and state.lesson.phase == "lesson_done" then
    return require("typr.lessons.ui").lesson_results()
  end

  local txts = {
    { lessons_mode and require("typr.lessons.ui").results_label() or "Results:", "Added" },
    { "  Words : " .. stats.correct_word_ratio },
    { "    Accuracy: " .. stats.accuracy .. "%" },
    { "_pad_" },
    { "    " .. s.secs .. "s  " },
    { " WPM ", "pmenusel" },
    { " " .. stats.wpm .. " ", "visual" },
  }

  local totalstrlen = 0

  for _, v in ipairs(txts) do
    totalstrlen = totalstrlen + vim.api.nvim_strwidth(v[1])
  end

  local lines = { voltui.hpad(txts, state.w - (state.xpad * 2) - 4 ) }
  voltui.border(lines)
  table.insert(lines, {})
  return lines
end

-- lessons: learned keys under the text (no lines in other modes)
M.lessonkeys = function()
  return require("typr.lessons.ui").keys()
end

M.mappings = function()
  if state.config.mode == "lessons" then
    return require("typr.lessons.ui").hints()
  end

  return {
    {
      { " ESC ", "visual" },
      { " or ", "commentfg" },
      { " q ", "visual" },
      { " - Quit ", "commentfg" },

      { "  " },

      { " i ", "visual" },
      { " - Start ", "commentfg" },

      { "                   " },

      { " CTRL ", "visual" },
      { " " },
      { " R ", "visual" },
      { " - Restart ", "commentfg" },
    },
  }
end

return M
