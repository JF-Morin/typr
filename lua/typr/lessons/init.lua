-- Lesson session controller: which lesson/step is being typed, what happens when a step
-- ends, moving between steps and lessons. The typing itself is typr's normal test.

local M = {}

local state = require "typr.state"
local curriculum_mod = require "typr.lessons.curriculum"
local progress = require "typr.lessons.progress"
local textgen = require "typr.lessons.textgen"

-- mode and line count to go back to when leaving lessons mode
local saved = { mode = "words", linecount = 3 }

local cfg = function()
  return state.config.lessons
end

-- the typing session lessons run in (shared with words / phrases until lessons get their own tab)
local session = function()
  return require("typr").typing_session()
end

-- the typing window is open
local window_open = function()
  return session().buf ~= nil
end

-- state.lesson = {
--   data, curriculum, cs,     -- progress file, curriculum, this curriculum's progress
--   id, step_i,               -- lesson and step being typed
--   results = {},             -- results of the finished steps of this attempt
--   phase = "typing" | "step_done" | "lesson_done",
--   outcome = nil,            -- progress.record() result + { result } once the lesson is done
-- }

local function notify(msg, level)
  vim.schedule(function()
    vim.notify(msg, level or vim.log.levels.WARN)
  end)
end

-- load progress and build the curriculum, once per session
M.ensure = function()
  if state.lesson then
    return state.lesson
  end

  local data, warning = progress.load(cfg().filepath)
  if warning then
    notify(warning)
  end

  local curriculum = curriculum_mod.from_config(state.config)
  local cs = progress.get(data, curriculum)

  state.lesson = { data = data, curriculum = curriculum, cs = cs }
  M.set_lesson(cs.current)
  return state.lesson
end

-- select a lesson and go back to its first step (does not redraw, see M.start)
M.set_lesson = function(id)
  local s = state.lesson
  s.id = id
  s.step_i = 1
  s.results = {}
  s.phase = "typing"
  s.outcome = nil
end

M.lesson = function()
  local s = state.lesson
  return s and s.curriculum.by_id[s.id]
end

M.step = function()
  local lesson = M.lesson()
  return lesson and lesson.steps[state.lesson.step_i]
end

-- text of the current step; registered as utils.mode_funcs.lessons
M.gen_lines = function(sess)
  local s = M.ensure()
  local lesson = M.lesson()
  local step = M.step()
  local entry = s.cs.lessons[s.id] or {}

  sess.linecount = cfg().lines[step] or 2

  return textgen.generate(lesson, step, {
    lines = sess.linecount,
    width = state.w_with_pad,
    adaptive = cfg().adaptive,
    key_misses = entry.key_misses,
    char_accuracy = state.data.char_accuracy,
    min_word_pool = cfg().min_word_pool,
  })
end

-- called by utils.on_finish once the step's stats are computed, before the redraw
M.on_step_finish = function(sess)
  local s = state.lesson
  local stats = sess.stats
  local lesson = M.lesson()

  local misses = {}
  for k, n in pairs(stats.char_misses or {}) do
    if k ~= " " then
      misses[k] = n
    end
  end

  table.insert(s.results, {
    correct = stats.typed_char_count,
    total = stats.total_char_count,
    secs = sess.secs,
    misses = misses,
  })

  -- per key accuracy/speed feed the main stats, the test level stats (wpm history...) do not
  local stats_utils = require "typr.stats.utils"
  stats_utils.save_key_stats(stats)
  stats_utils.save_str_tofile(state.data)

  if s.step_i < #lesson.steps then
    s.phase = "step_done"
    return
  end

  local result = progress.aggregate(s.results)
  s.outcome = progress.record(s.cs, s.curriculum, s.id, result, cfg())
  s.outcome.result = result
  s.phase = "lesson_done"

  local ok, err = pcall(progress.save, cfg().filepath, s.data)
  if not ok then
    notify("typr: could not save lesson progress: " .. tostring(err), vim.log.levels.ERROR)
  end
end

-------------------------------- navigation --------------------------------

local function reset_test()
  require("typr.api").reset_test()
end

-- start a lesson from its first step
M.start = function(id)
  M.ensure()
  M.set_lesson(id)
  reset_test()
end

-- <CR>: continue after a step or a lesson
M.continue = function()
  local s = state.lesson
  if not s then
    return
  end

  if s.phase == "step_done" then
    s.step_i = s.step_i + 1
    s.phase = "typing"
    reset_test()
  elseif s.phase == "lesson_done" then
    if s.outcome.passed then
      local next_lesson = curriculum_mod.next(s.curriculum, s.id)
      M.start(next_lesson and next_lesson.id or s.outcome.current)
    else
      M.start(s.id)
    end
  else
    return
  end

  vim.cmd.startinsert()
end

-- <C-r>: new text for the step being typed, retry a finished step, or retry a finished lesson
M.restart = function()
  local s = state.lesson
  if not s then
    return
  end

  if s.phase == "step_done" then
    table.remove(s.results)
    s.phase = "typing"
  elseif s.phase == "lesson_done" then
    M.set_lesson(s.id)
  end

  reset_test()
end

-------------------------------- mode --------------------------------

M.active = function()
  return state.config.mode == "lessons"
end

M.enter = function()
  if M.active() then
    return
  end

  saved.mode = state.config.mode
  saved.linecount = session().linecount

  state.config.mode = "lessons"
  state.config.numbers = false
  state.config.symbols = false
  state.config.random = false
  state.lesson = nil -- reload progress, start at the current lesson

  if window_open() then
    reset_test()
  end
end

M.leave = function()
  if not M.active() then
    return
  end

  state.config.mode = saved.mode ~= "lessons" and saved.mode or "words"
  state.lesson = nil
  session().linecount = saved.linecount

  if window_open() then
    reset_test()
  end
end

M.toggle = function()
  if M.active() then
    M.leave()
  else
    M.enter()
  end
end

-- window closed: an unfinished attempt is dropped, next open starts at the current lesson
M.on_close = function()
  state.lesson = nil
end

-- :TyprLessons: lessons mode in the Typing tab (lessons get their own tab in phase 3)
M.open = function()
  M.enter()
  require("typr.window").open "typing"
end

-- forget the progress of the current curriculum
M.reset_progress = function()
  local data = progress.load(cfg().filepath)
  local curriculum = curriculum_mod.from_config(state.config)

  if vim.fn.confirm("Reset typr lesson progress for " .. curriculum.key .. "?", "&Yes\n&No", 2) ~= 1 then
    return
  end

  progress.reset(data, curriculum)
  progress.save(cfg().filepath, data)

  state.lesson = nil
  if window_open() and M.active() then
    reset_test()
  end
end

return M
