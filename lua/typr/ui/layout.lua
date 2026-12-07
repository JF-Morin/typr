local ui = require "typr.ui"

local empty_line = {
  lines = function()
    return { {} }
  end,
  name = "emptyline",
}

-- empty rows above the content, centering it in the window (Session:initialize_volt)
local pad = {
  lines = function(buf)
    local lines = {}
    for i = 1, require("typr.session").get(buf).pad do
      lines[i] = {}
    end
    return lines
  end,
  name = "pad",
}

return {
  pad,

  {
    lines = ui.headerbtns,
    name = "headerbtns",
  },

  empty_line,

  {
    lines = ui.words,
    name = "words",
  },

  empty_line,

  {
    lines = ui.lessonkeys,
    name = "lessonkeys",
  },

  {
    lines = ui.stats,
    name = "stats",
  },

  {
    lines = ui.mappings,
    name = "mappings",
  },
}
