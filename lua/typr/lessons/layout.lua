-- Layout of the Lessons tab's typing view: lesson header, text, keys row, results, hints.
-- Same rows as the Typing tab's layout (ui/layout.lua) plus the keys row.

local ui = require "typr.ui"
local lessons_ui = require "typr.lessons.ui"
local state = require "typr.state"
local voltui = require "volt.ui"

local empty_line = {
  lines = function()
    return { {} }
  end,
  name = "emptyline",
}

return {
  {
    lines = function(buf)
      local lines = {}
      for i = 1, require("typr.session").get(buf).pad do
        lines[i] = {}
      end
      return lines
    end,
    name = "pad",
  },

  {
    lines = function()
      local lines = { voltui.hpad(lessons_ui.header(), state.w - (state.xpad * 2) - 4) }
      voltui.border(lines)
      return lines
    end,
    name = "header",
  },

  empty_line,

  {
    lines = ui.words,
    name = "words",
  },

  empty_line,

  {
    lines = lessons_ui.keys,
    name = "lessonkeys",
  },

  {
    lines = ui.stats,
    name = "stats",
  },

  {
    lines = lessons_ui.hints,
    name = "mappings",
  },
}
