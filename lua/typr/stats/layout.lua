local dashboard = require "typr.stats.dashboard"
local keystrokes = require "typr.stats.keystrokes"
local voltui = require "volt.ui"
local state = require "typr.state"
local history = require "typr.stats.history"
local lessons = require "typr.stats.lessons"

local components = {
  ["  Dashboard"] = dashboard,
  Keystrokes = keystrokes,
  ["  History"] = history,
  ["󰑴 Lessons"] = lessons,
}

-- sub-tab names, as shown (with icons); keys D / K / H / L
local names = { "  Dashboard", "Keystrokes", "  History", "󰑴 Lessons" }

local vertical_layout = {
  {
    lines = function()
      local data = { names[1], names[2], "_pad_", names[3], names[4] }
      return voltui.tabs(data, state.w_with_pad, { active = state.stats_view.tab })
    end,
    name = "tabs",
  },

  {
    lines = function()
      return { {} }
    end,
    name = "emptyline",
  },

  {
    lines = function()
      return components[state.stats_view.tab]()
    end,
    name = "typrStats",
  },
}

-- the stats tab: sub-tabs Dashboard / Keystrokes / History / Lessons
vertical_layout.subtabs = names
return vertical_layout
