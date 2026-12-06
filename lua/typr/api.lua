local M = {}
local volt = require "volt"
local state = require "typr.state"
local utils = require "typr.utils"
local voltstate = require "volt.state"

local lessons_mode = function()
  return state.config.mode == "lessons"
end

-- Start a new test in the open window: new text, timer and stats reset, window resized to the
-- current line count (lessons set it per step). The height is read back from volt, which sums
-- the line counts of the layout sections, so it is right whether or not a test just finished.
M.reset_test = function()
  state.reset_vars()
  utils.gen_default_lines()

  require("typr").initialize_volt()
  state.h = voltstate[state.buf].h

  utils.set_emptylines()
  vim.api.nvim_win_set_height(state.win, state.h)
  volt.redraw(state.buf, "all")
  vim.api.nvim_win_set_cursor(state.win, { state.words_row + 1, state.xpad })
end

M.toggle_lessons = function()
  require("typr.lessons").toggle()
end

M.redraw_words_header = function(mode)
  state.config.mode = mode or "words"
  volt.redraw(state.buf, "headerbtns")
  utils.gen_default_lines()
  volt.redraw(state.buf, "words")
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

  local diff = x - state.linecount
  state.linecount = x
  state.h = state.h + diff
  utils.gen_default_lines()
  utils.set_emptylines()
  vim.api.nvim_win_set_height(state.win, state.h)

  require("typr").initialize_volt()

  volt.redraw(state.buf, "all")
end

M.restart = function()
  if lessons_mode() then
    require("typr.lessons").restart()
    return
  end

  if state.stats.rawpm == 0 then
    return
  end

  state.reset_vars()

  state.h = state.h - 2
  vim.api.nvim_win_set_height(state.win, state.h)
  utils.set_emptylines()
  utils.gen_default_lines()
  require("typr").initialize_volt()
  volt.redraw(state.buf, "all")
end

return M
