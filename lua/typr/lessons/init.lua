-- Lesson controller of the Lessons tab: which lesson/step is being typed, what happens when a
-- step ends, moving between steps, lessons and the map. Each step is a normal typing test in
-- the lessons session (lua/typr/session.lua), shown in the tab's typing view.

local M = {}

local state = require "typr.state"
local curriculum_mod = require "typr.lessons.curriculum"
local progress = require "typr.lessons.progress"
local textgen = require "typr.lessons.textgen"

local cfg = function()
  return state.config.lessons
end

local window = function()
  return require "typr.window"
end

-- the typing session of the Lessons tab, created once and reused each time the window opens
M.session = function()
  if not state.sessions.lessons then
    state.sessions.lessons = require("typr.session").new {
      name = "lessons",
      layout = require "typr.lessons.layout",
      gen_lines = function(sess)
        return M.gen_lines(sess)
      end,
      on_finish = function(sess)
        M.on_step_finish(sess)
      end,
    }
  end
  return state.sessions.lessons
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

-- text of the current step (the lessons session's gen_lines)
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

-- the lessons session's on_finish: the step's stats are computed, results not drawn yet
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
  M.session():reset()
end

-- start a lesson from its first step, in the tab's typing view
M.start = function(id)
  M.ensure()
  M.set_lesson(id)
  window().show_lessons_view "typing"
  reset_test()
end

-- back to the lesson map; an unfinished attempt is dropped
M.back_to_map = function()
  local s = state.lesson
  if s then
    M.set_lesson(s.id)
  end
  M.session():reset_vars()
  window().show_lessons_view "map"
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
    if not s.outcome.passed then
      M.start(s.id)
    else
      local next_lesson = curriculum_mod.next(s.curriculum, s.id)
      if not next_lesson then
        M.back_to_map()
        return
      end
      M.start(next_lesson.id)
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

-------------------------------- views --------------------------------

-- create the buffer of the Lessons tab's typing view
M.create_view = function()
  local sess = M.session()
  M.ensure()
  local buf = sess:create_view()

  local map = function(key, fn)
    vim.keymap.set("n", key, fn, { buffer = buf })
  end
  map("<CR>", M.continue)
  map("<C-r>", function()
    sess:place_cursor()
    M.restart()
  end)
  map("<BS>", M.back_to_map)
  map("L", M.back_to_map)

  sess:user_hooks()
  return buf
end

-- window closed: an unfinished attempt is dropped, next open starts on the map at the current lesson
M.on_close = function()
  state.lesson = nil
  state.lessons_view = "map"
end

-- :TyprLessons
M.open = function()
  window().open "lessons"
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
  state.lessons_view = "map"
  if window().is_open() and state.tab == "lessons" then
    window().show "lessons"
  end
end

return M
