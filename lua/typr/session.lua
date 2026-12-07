-- A typing session: one typing test shown in one buffer. Holds everything about the test
-- (target text, what was typed, timer, stats) so several tests can exist at the same time.
-- The buffer is a view of the typr window (state.win), which has a fixed height (state.h).

local M = {}

local api = vim.api
local state = require "typr.state"
local volt = require "volt"
local voltstate = require "volt.state"
local utils = require "typr.utils"

local Session = {}
Session.__index = Session

-- buffer -> session, so volt section renderers (called with the buffer) find their session
M.by_buf = {}

M.get = function(buf)
  return M.by_buf[buf]
end

local function new_stats()
  return {
    accuracy = 0,
    wpm = 0,
    rawpm = 0,
    correct_word_ratio = "?",
    total_char_count = 0,
    typed_char_count = 0,
    char_times = {},
    char_stats = { all = 0, wrong = 0 },
    word_stats = { all = 0, wrong = 0 },
  }
end

-- opts:
--   name        "typing" | "lessons"
--   layout      volt layout of the buffer
--   gen_lines   function(session) -> list of target lines (session.linecount of them)
--   on_finish   function(session), stats computed, before the results are drawn (optional)
--   after_finish function(session), after the results are drawn (optional)
--   linecount   initial line count (default 2)
M.new = function(opts)
  local s = setmetatable({
    name = opts.name,
    layout = opts.layout,
    gen_lines = opts.gen_lines,
    on_finish = opts.on_finish,
    after_finish = opts.after_finish,
    linecount = opts.linecount or 2,
    words_row = 4,
    pad = 0, -- empty rows above the content, to center it vertically
    default_lines = {},
    ui_lines = {},
    timer = vim.uv.new_timer(),
  }, Session)

  s:reset_vars()
  return s
end

-------------------------------- lifecycle --------------------------------

function Session:reset_vars()
  self.lastchar = nil
  self.lasttime = 0
  self.secs = 0
  self.finished = false
  self.paused = false
  self.stats = new_stats()
  self.timer:stop()
end

-- register the buffer showing this session
function Session:set_buf(buf)
  self.buf = buf
  M.by_buf[buf] = self
end

-- the buffer is gone (window closed): forget it, the session object can be reused
function Session:detach()
  self:reset_vars()
  if self.buf then
    M.by_buf[self.buf] = nil
  end
  self.buf = nil
end

-- the window shows this session's buffer
function Session:shown()
  return state.win ~= nil and api.nvim_win_is_valid(state.win) and api.nvim_win_get_buf(state.win) == self.buf
end

-- register the layout with volt. recenter: recompute the padding that centers the content in
-- the window, leaving room for the results box so the text doesn't move when a test ends
function Session:initialize_volt(recenter)
  local gen = function()
    volt.gen_data {
      { buf = self.buf, layout = self.layout, xpad = state.xpad, ns = state.ns },
    }
  end

  if recenter then
    self.pad = 0
    gen()
    local results_rows = self.finished and 0 or 2
    self.pad = math.max(0, math.floor((state.h - voltstate[self.buf].h - results_rows) / 2))
  end

  gen()

  -- the typed lines start right after the "words" section's first row
  for _, section in ipairs(voltstate[self.buf].layout) do
    if section.name == "words" then
      self.words_row = section.row
      break
    end
  end
end

-- buffer rows: the window's height, more if the content is taller (small terminals: scrolls)
function Session:height()
  return math.max(state.h, voltstate[self.buf].h)
end

function Session:place_cursor()
  if self:shown() then
    api.nvim_win_set_cursor(state.win, { self.words_row + 1, state.xpad })
  end
end

-- start a new test: new text, timer and stats reset, content re-centered
function Session:reset()
  self:reset_vars()
  self:gen_default_lines()
  self:initialize_volt(true)
  self:set_emptylines()
  volt.redraw(self.buf, "all")
  self:place_cursor()
end

-- re-center without changing the test (window resized while no test is in progress)
function Session:relayout()
  self:initialize_volt(true)
  self:set_emptylines()
  volt.redraw(self.buf, "all")
  self:place_cursor()
end

-------------------------------- text --------------------------------

function Session:gen_default_lines()
  self.default_lines = self:gen_lines()

  local ui_lines = {}

  for _, v in ipairs(self.default_lines) do
    local line = {}
    for word in string.gmatch(v, "%S+") do
      table.insert(line, { word .. " ", "commentfg" })
    end

    table.insert(ui_lines, line)
  end

  self.ui_lines = ui_lines
end

function Session:set_emptylines()
  local maxline = (self.linecount + self.words_row)
  self.words_row_end = maxline

  local lines = {}

  for i = 1, self:height() do
    local str = (i > self.words_row and i <= maxline) and "" or string.rep(" ", state.w_with_pad)
    table.insert(lines, str)
  end

  api.nvim_buf_set_lines(self.buf, 0, -1, false, lines)

  -- replacing the lines moves the extmarks of rows that no longer exist onto the last row,
  -- where they would be drawn over the new content; every caller redraws everything next
  api.nvim_buf_clear_namespace(self.buf, state.ns, 0, -1)
end

-------------------------------- results --------------------------------

function Session:count_correct_words()
  local count = 0
  local unmatched_count = 0
  local curchar_count = 0
  local total_char_count = 0
  local userlines = {}

  for _, line in ipairs(self.ui_lines) do
    userlines = vim.list_extend(userlines, line)
  end

  for _, v in ipairs(userlines) do
    local wordslen = #vim.split(v[1], " ")

    if v[2] == "Added" then
      count = count + wordslen
      curchar_count = curchar_count + #v[1]
    elseif v[2] == "Removed" and v[1] ~= " " and v[1] ~= "" then
      unmatched_count = unmatched_count + wordslen
    end

    total_char_count = total_char_count + #v[1]
  end

  local total_words = count + unmatched_count
  self.stats.correct_word_ratio = count .. " / " .. total_words
  self.stats.word_stats = { all = total_words, wrong = unmatched_count }
  self.stats.wpm = math.floor(((curchar_count / 5) / self.secs) * 60)
  self.stats.rawpm = math.floor(((total_char_count / 5) / self.secs) * 60)
end

function Session:get_accuracy()
  local mystr = ""

  for _, line in ipairs(self.ui_lines) do
    for _, val in ipairs(line) do
      if val[2] == "Added" then
        mystr = mystr .. val[1]
      end
    end
  end

  local mystrlen = #mystr
  local total_char_count = #table.concat(self.default_lines)
  local accuracy = (mystrlen / total_char_count) * 100

  self.stats.accuracy = math.floor(accuracy)
  self.stats.total_char_count = total_char_count
  self.stats.typed_char_count = mystrlen
end

function Session:char_accuracy()
  local userlines = vim.tbl_map(function(line)
    local userwords = vim.tbl_map(function(v)
      return v[1]
    end, line)

    local userstrs = table.concat(userwords, "")

    return vim.split(userstrs, "")
  end, self.ui_lines)

  local default_lines = vim.tbl_map(function(line)
    return vim.split(line, "")
  end, self.default_lines)

  local wrongchars = {}
  local wrongchars_count = 0
  local totalchars_count = 0
  local rightchars = {}
  local result = {}

  for i, line in ipairs(default_lines) do
    for j, char in ipairs(line) do
      totalchars_count = totalchars_count + 1
      if userlines[i][j] == char then
        rightchars[char] = (rightchars[char] or 0) + 1
      else
        wrongchars[char] = (wrongchars[char] or 0) + 1
        wrongchars_count = wrongchars_count + 1
      end
    end
  end

  self.stats.char_stats = { all = totalchars_count, wrong = wrongchars_count }
  self.stats.char_misses = wrongchars

  -- include chars that were never typed correctly, otherwise they would not be recorded at all
  for key in pairs(vim.tbl_extend("force", {}, rightchars, wrongchars)) do
    local right = rightchars[key] or 0
    local sum = (wrongchars[key] or 0) + right
    result[key] = math.floor((right / sum) * 100)
  end

  self.stats.char_accuracy = result
end

function Session:char_times_calc()
  local chars = {}
  local pressed = {}

  for _, v in ipairs(self.stats.char_times) do
    if v[1] ~= "" and v[1] ~= " " then
      chars[v[1]] = (chars[v[1]] or 0) + v[2]
      pressed[v[1]] = (pressed[v[1]] or 0) + 1
    end
  end

  for k, v in pairs(chars) do
    chars[k] = v / pressed[k]
  end

  self.stats.char_times = chars
end

-------------------------------- typing --------------------------------

-- delay: ms before the first tick (0 at the start of a test: the first second counts at once)
function Session:start_timer(delay)
  self.timer:start(
    delay or 0,
    1000,
    vim.schedule_wrap(function()
      self.secs = self.secs + 1
      if self.buf then
        volt.redraw(self.buf, "stats")
      end
    end)
  )
end

-- a test has started and is not finished
function Session:in_progress()
  return self.lastchar ~= nil and not self.finished
end

-- the view is hidden (tab switch): stop the clock until the next keystroke in this test
function Session:pause()
  if self:in_progress() and not self.paused then
    self.timer:stop()
    self.paused = true
  end
end

-- where typing continues in a test in progress: after the last typed character, or at the
-- start of the next line when the last typed line is complete
function Session:resume_position()
  local last
  for row = self.words_row + 1, self.words_row_end do
    local line = api.nvim_buf_get_lines(self.buf, row - 1, row, false)[1] or ""
    if line ~= "" then
      last = row
    end
  end

  if not last then
    return { self.words_row + 1, state.xpad }
  end

  local line = api.nvim_buf_get_lines(self.buf, last - 1, last, false)[1]
  local target = self.default_lines[last - self.words_row] or ""
  if #line >= #target + state.xpad and last < self.words_row_end then
    return { last + 1, state.xpad }
  end
  return { last, #line }
end

function Session:finish()
  self.timer:stop()
  self.finished = true
  vim.cmd.stopinsert()

  vim.schedule(function()
    self:get_accuracy()
    self:count_correct_words()
    self:char_accuracy()
    self:char_times_calc()

    if self.on_finish then
      self:on_finish()
    end

    -- same padding: the results use the rows kept free for them
    self:initialize_volt()
    self:set_emptylines()
    volt.redraw(self.buf, "all")

    if self.after_finish then
      self:after_finish()
    end
  end)
end

function Session:handle_test_end()
  local pos = api.nvim_win_get_cursor(state.win)
  local curline_endcol = #self.default_lines[pos[1] - self.words_row]
  local cur_col = pos[2] - 1

  if cur_col == curline_endcol then
    if self.words_row_end == pos[1] then
      self:finish()
      return
    end

    vim.schedule(function()
      api.nvim_win_set_cursor(state.win, { pos[1] + 1, state.xpad })
    end)
  end
end

-- create the session's buffer: a typing view of the typr window (state.h must be set, the
-- content is centered in it). The caller adds the view's mappings.
function Session:create_view()
  local buf = api.nvim_create_buf(false, true)
  self:set_buf(buf)

  self:gen_default_lines()
  self:initialize_volt(true)

  volt.run(buf, {
    custom_empty_lines = function()
      self:set_emptylines()
    end,
  })

  vim.bo[buf].filetype = "typr"
  vim.bo[buf].ma = true

  self:attach()

  api.nvim_buf_call(buf, function()
    pcall(function()
      require("cmp").setup.buffer { enabled = false }
    end)
  end)

  local map = function(mode, key, fn)
    vim.keymap.set(mode, key, fn, { buffer = buf })
  end
  -- start typing, or continue a test in progress where it stopped
  map("n", "i", function()
    if self:in_progress() and self:shown() then
      api.nvim_win_set_cursor(state.win, self:resume_position())
    else
      self:place_cursor()
    end
    vim.cmd.startinsert()
  end)
  map("n", "o", "")
  map("i", "<cr>", "")

  return buf
end

-- user hooks of a typing view, once its mappings are set
function Session:user_hooks()
  if state.config.mappings then
    state.config.mappings(self.buf)
  end
  if type(state.config.on_attach) == "function" then
    state.config.on_attach(self.buf)
  end
end

-- follow typing in the session's buffer
function Session:attach()
  api.nvim_buf_attach(self.buf, false, {
    on_lines = function(_, buf, _, line)
      if self.buf ~= buf then
        return true -- buffer replaced: detach
      end

      if api.nvim_get_mode().mode == "i" then
        if not self.lastchar then
          self:start_timer()
        elseif self.paused then
          -- back from another view: the clock goes on, the time away isn't a key's time
          self.paused = false
          self.lasttime = 0
          self:start_timer(1000)
        end
      end

      local curline = api.nvim_get_current_line():sub(3)
      local words_row = line - self.words_row + 1
      local default_line = self.default_lines[words_row]

      if not default_line then
        return
      end

      self.ui_lines[words_row] = utils.gen_lines_diff(default_line, curline)

      api.nvim_buf_set_extmark(self.buf, state.ns, line, 0, {
        virt_text = self.ui_lines[words_row],
        virt_text_win_col = state.xpad,
        id = line + 1,
      })

      self.lastchar = curline:sub(-1)

      -- time since the previous key; the first key of a test has none
      local cur = vim.uv.hrtime()
      if self.lasttime > 0 then
        table.insert(self.stats.char_times, { self.lastchar, (cur - self.lasttime) / 1e6 })
      end
      self.lasttime = cur

      self:handle_test_end()
    end,
  })
end

return M
