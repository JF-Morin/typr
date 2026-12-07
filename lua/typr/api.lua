local M = {}
local volt = require "volt"
local state = require "typr.state"

local lessons_mode = function()
  return state.config.mode == "lessons"
end

-- the typing window's session (lua/typr/session.lua)
local session = function()
  return require("typr").typing_session()
end

-- start a new test in the open window, see Session:reset()
M.reset_test = function()
  session():reset()
end

M.toggle_lessons = function()
  require("typr.lessons").toggle()
end

M.redraw_words_header = function(mode)
  local s = session()
  state.config.mode = mode or "words"
  volt.redraw(s.buf, "headerbtns")
  s:gen_default_lines()
  volt.redraw(s.buf, "words")
end

-- symbols / numbers / random only apply to words mode
M.toggle_symbols = function()
  if lessons_mode() then
    return
  end
  state.config.symbols = not state.config.symbols
  M.redraw_words_header()
end

M.toggle_numbers = function()
  if lessons_mode() then
    return
  end
  state.config.numbers = not state.config.numbers
  M.redraw_words_header()
end

M.toggle_random = function()
  if lessons_mode() then
    return
  end
  state.config.random = not state.config.random
  M.redraw_words_header()
end

M.toggle_phrases = function()
  -- from lessons, go straight to phrases
  if lessons_mode() then
    require("typr.lessons").leave()
    state.config.mode = "words" -- so the toggle below always lands on phrases
  end

  state.config.mode = state.config.mode == "phrases" and "words" or "phrases"

  if state.config.mode == "phrases" then
    state.config.numbers = false
    state.config.symbols = false
    state.config.random = false
  end

  M.redraw_words_header(state.config.mode)
end

M.set_linecount = function(x)
  -- each lesson step has its own line count
  if lessons_mode() then
    return
  end

  local s = session()
  local diff = x - s.linecount
  s.linecount = x
  state.h = state.h + diff
  s:gen_default_lines()
  s:set_emptylines()
  vim.api.nvim_win_set_height(state.win, state.h)

  s:initialize_volt()

  volt.redraw(s.buf, "all")
end

M.restart = function()
  if lessons_mode() then
    require("typr.lessons").restart()
    return
  end

  local s = session()
  if s.stats.rawpm == 0 then
    return
  end

  s:reset_vars()

  state.h = state.h - 2
  vim.api.nvim_win_set_height(state.win, state.h)
  s:set_emptylines()
  s:gen_default_lines()
  s:initialize_volt()
  volt.redraw(s.buf, "all")
end

return M
