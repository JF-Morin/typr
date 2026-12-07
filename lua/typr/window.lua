-- The typr window: one floating window with a tab bar (its winbar). Each tab is a buffer
-- (a "view") shown in the window; switching tabs swaps the buffer, so a hidden view keeps
-- everything, including a test in progress. See docs/unified-window.md.

local M = {}
local api = vim.api
local state = require "typr.state"

M.tabs = {
  { id = "typing", label = "󰌌 Typing" },
  { id = "lessons", label = "󰑴 Lessons" },
  { id = "stats", label = "󰄨 Stats" },
}

local augroup = api.nvim_create_augroup("TyprWindow", { clear = true })

local function tab_index(id)
  for i, tab in ipairs(M.tabs) do
    if tab.id == id then
      return i
    end
  end
end

M.is_open = function()
  return state.win ~= nil and api.nvim_win_is_valid(state.win)
end

-- text rows: the tallest view (Stats), or the screen minus border, tab bar, command line and margin
local function text_rows()
  return math.max(1, math.min(state.stats_h, vim.o.lines - 6))
end

local function win_config()
  local height = state.h + 1 -- tab bar
  return {
    relative = "editor",
    width = state.w,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - state.w) / 2) - 1),
    style = "minimal",
    border = "single",
    zindex = 100,
  }
end

local function dim_config()
  return {
    focusable = false,
    row = 0,
    col = 0,
    width = vim.o.columns,
    height = vim.o.lines - 2,
    relative = "editor",
    style = "minimal",
    border = "none",
  }
end

-------------------------------- tab bar --------------------------------

local function set_highlights()
  for _, ns in ipairs { 0, state.ns } do
    api.nvim_set_hl(ns, "TyprTabActive", { link = "PmenuSel", default = true })
    api.nvim_set_hl(ns, "TyprTab", { link = "Comment", default = true })
  end
  api.nvim_set_hl(state.ns, "WinBar", { link = "TyprNormal" })
  api.nvim_set_hl(state.ns, "WinBarNC", { link = "TyprNormal" })
end

-- winbar click handler (mouse): minwid = tab index
_G.TyprTabClick = function(minwid)
  local tab = M.tabs[minwid]
  if tab then
    M.show(tab.id)
  end
end

M.winbar = function()
  local parts = {}
  for i, tab in ipairs(M.tabs) do
    local hl = tab.id == state.tab and "%#TyprTabActive#" or "%#TyprTab#"
    table.insert(parts, ("%%%d@v:lua.TyprTabClick@%s %s %%X%%*"):format(i, hl, tab.label))
  end
  return " " .. table.concat(parts, " ") .. "%=%#TyprTab#<Tab> next tab "
end

-- window options: style = "minimal" ones are reapplied after every buffer swap
local function set_win_options()
  local wo = vim.wo[state.win]
  wo.number = false
  wo.relativenumber = false
  wo.cursorline = false
  wo.signcolumn = "no"
  wo.foldcolumn = "0"
  wo.spell = false
  wo.list = false
  wo.statuscolumn = ""
  wo.wrap = true
  wo.sidescrolloff = 0
  wo.virtualedit = "all"
  wo.winbar = M.winbar()
end

-------------------------------- views --------------------------------

-- keys of every view
local function common_mappings(buf)
  local map = function(key, fn)
    vim.keymap.set("n", key, fn, { buffer = buf })
  end
  map("<Tab>", M.next_tab)
  map("<S-Tab>", M.prev_tab)
  map("<C-t>", M.next_tab)
  map("q", M.close)
  map("<Esc>", M.close)
end

local function create_views()
  -- Stats first: its height sets the window's
  local stats_buf, stats_h = require("typr.stats").create_view()
  state.stats_h = stats_h
  state.h = text_rows()

  state.views = {
    stats = stats_buf,
    typing = require("typr").create_typing_view(),
    lessons_map = require("typr.lessons.map").create_view(),
    lessons_typing = require("typr.lessons").create_view(),
  }
  state.lessons_view = state.lessons_view or "map"

  for _, buf in pairs(state.views) do
    common_mappings(buf)
  end
end

-- the tab :Typr opens on
local function default_tab()
  local tab = state.config.default_tab
  if tab == "last" or not tab_index(tab) then
    return state.last_tab or "typing"
  end
  return tab
end

-------------------------------- open / switch / close --------------------------------

-- buffer of a tab: the Lessons tab shows its map or its typing view
local function tab_buf(tab)
  if tab == "lessons" then
    return state.views[state.lessons_view == "typing" and "lessons_typing" or "lessons_map"]
  end
  return state.views[tab]
end

M.open = function(tab)
  tab = tab or default_tab()

  if M.is_open() then
    api.nvim_set_current_win(state.win)
    M.show(tab)
    return
  end

  require "typr.ui.hl"(0)
  set_highlights()

  create_views()

  -- the stats colors mix volt's ExRed / ExGreen... which exist once volt has drawn a view
  require "typr.ui.hl"(state.ns, "stats")

  state.dim_buf = api.nvim_create_buf(false, true)
  state.dim_win = api.nvim_open_win(state.dim_buf, false, dim_config())
  vim.wo[state.dim_win].winblend = 20

  state.win = api.nvim_open_win(tab_buf(tab), true, win_config())
  api.nvim_win_set_hl_ns(state.win, state.ns)
  api.nvim_set_hl(state.ns, "FloatBorder", { link = "typrborder" })
  api.nvim_set_hl(state.ns, "Normal", { link = "typrnormal" })

  api.nvim_create_autocmd("WinClosed", {
    group = augroup,
    pattern = tostring(state.win),
    callback = function()
      vim.schedule(M.close)
    end,
  })

  api.nvim_create_autocmd("VimResized", {
    group = augroup,
    callback = M.resize,
  })

  M.show(tab)

  if tab == "typing" and state.config.insert_on_start then
    vim.cmd.startinsert()
  end
end

M.show = function(tab)
  if not M.is_open() then
    return M.open(tab)
  end

  local buf = tab_buf(tab)
  if not buf then
    return
  end

  local current = api.nvim_win_get_buf(state.win)
  if current ~= buf then
    -- a test in progress in the view being hidden: its clock stops while away
    local leaving = require("typr.session").get(current)
    if leaving then
      leaving:pause()
    end
    api.nvim_win_set_buf(state.win, buf)
  end

  state.tab = tab
  state.last_tab = tab
  set_win_options()

  if buf == state.views.stats then
    require("typr.stats").refresh(buf)
    api.nvim_win_set_cursor(state.win, { 1, 0 })
  elseif buf == state.views.lessons_map then
    require("typr.lessons.map").refresh(buf)
  else
    -- typing views: a test in progress keeps its cursor
    local s = require("typr.session").get(buf)
    if not s.lastchar then
      s:place_cursor()
    end
  end
end

-- switch the Lessons tab between its map and its typing view
M.show_lessons_view = function(view)
  state.lessons_view = view
  M.show "lessons"
end

local function cycle(step)
  local i = tab_index(state.tab) or 1
  local n = #M.tabs
  M.show(M.tabs[(i - 1 + step) % n + 1].id)
end

M.next_tab = function()
  cycle(1)
end

M.prev_tab = function()
  cycle(-1)
end

-- terminal resized: new height and position, views re-laid out
M.resize = function()
  if not M.is_open() then
    return
  end

  state.h = text_rows()
  api.nvim_win_set_config(state.win, win_config())
  if state.dim_win and api.nvim_win_is_valid(state.dim_win) then
    api.nvim_win_set_config(state.dim_win, dim_config())
  end

  -- typing views are re-centered unless a test is in progress (its typed lines would move)
  for _, s in ipairs { require("typr").typing_session(), require("typr.lessons").session() } do
    if s.buf and not s:in_progress() then
      s:relayout()
    end
  end

  if state.tab == "lessons" and state.lessons_view == "map" then
    require("typr.lessons.map").refresh(state.views.lessons_map)
  end
end

M.close = function()
  if not state.views or not next(state.views) then
    return
  end

  local bufs = vim.tbl_values(state.views)
  table.insert(bufs, state.dim_buf)
  state.views = {}

  api.nvim_clear_autocmds { group = augroup }

  require("typr").typing_session():detach()
  require("typr.lessons").session():detach()
  require("typr.lessons").on_close()

  require("volt.utils").close { bufs = bufs }

  state.win = nil
  state.dim_win = nil
  state.dim_buf = nil
  state.tab = nil
end

return M
