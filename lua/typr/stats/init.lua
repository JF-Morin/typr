-- The Stats tab of the typr window: sub-tabs Dashboard / Keystrokes / History / Lessons.

local M = {}
local api = vim.api
local state = require "typr.state"
local volt = require "volt"
local voltstate = require "volt.state"
local utils = require "typr.stats.utils"

-- :TyprStats
M.open = function()
  require("typr.window").open "stats"
end

-- sub-tabs have different heights: clear what a taller one drew before redrawing
local function redraw(buf)
  utils.init_volt(buf)
  api.nvim_buf_clear_namespace(buf, state.ns, 0, -1)
  volt.redraw(buf, "all")
end

local function show_subtab(buf, name)
  state.stats_view.tab = name
  redraw(buf)
end

-- create the stats buffer; returns it and the height of its tallest sub-tab
M.create_view = function()
  local subtab_names = require("typr.stats.layout").subtabs
  local buf = api.nvim_create_buf(false, true)

  -- every sub-tab is drawn in the same buffer: size it for the tallest one
  local current = state.stats_view.tab
  local h = 0
  for _, name in ipairs(subtab_names) do
    state.stats_view.tab = name
    utils.init_volt(buf)
    h = math.max(h, voltstate[buf].h)
  end
  state.stats_view.tab = current
  utils.init_volt(buf)

  volt.run(buf, { h = h, w = state.w_with_pad })
  vim.bo[buf].filetype = "typrstats"

  local map = function(key, fn)
    vim.keymap.set("n", key, fn, { buffer = buf })
  end

  map("D", function()
    show_subtab(buf, subtab_names[1])
  end)
  map("K", function()
    show_subtab(buf, subtab_names[2])
  end)
  map("H", function()
    show_subtab(buf, subtab_names[3])
  end)
  map("L", function()
    show_subtab(buf, subtab_names[4])
  end)
  map("m", function()
    state.stats_view.months_toggled = not state.stats_view.months_toggled
    volt.redraw(buf, "typrStats")
  end)

  return buf, h
end

-- redraw with the latest data (a test may have finished since the tab was last shown)
M.refresh = function(buf)
  redraw(buf)
end

return M
