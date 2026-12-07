-- Lesson progress: the typrlessons file (plain JSON), scoring, unlocking and best results.
-- Pure apart from load/save: every function takes the data it works on.

local M = {}

M.version = 1

M.new = function()
  return { version = M.version, curricula = {} }
end

-- returns data, warning (warning set when the file existed but could not be read;
-- it is then moved aside to <path>.corrupt so it is not overwritten)
M.load = function(path)
  local file = io.open(path, "r")
  if not file then
    return M.new()
  end

  local content = file:read "*a"
  file:close()

  local ok, data = pcall(vim.json.decode, content)
  if not ok or type(data) ~= "table" or type(data.curricula) ~= "table" then
    local backup = path .. ".corrupt"
    os.rename(path, backup)
    return M.new(), ("typr: could not read lesson progress, moved it to %s and started fresh"):format(backup)
  end

  data.version = data.version or M.version
  return data
end

-- written to a temporary file then renamed, so an interrupted write never leaves a broken file
M.save = function(path, data)
  vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")

  local tmp = path .. ".tmp"
  local file = assert(io.open(tmp, "w"))
  file:write(vim.json.encode(data))
  file:close()

  assert(os.rename(tmp, path))
end

-------------------------------- per curriculum --------------------------------

-- progress of one curriculum, created on first use
M.get = function(data, curriculum)
  local cs = data.curricula[curriculum.key]

  if not cs then
    cs = { lessons = {} }
    data.curricula[curriculum.key] = cs
  end

  cs.lessons = cs.lessons or {}
  cs.current = M.current(cs, curriculum)
  return cs
end

M.reset = function(data, curriculum)
  data.curricula[curriculum.key] = nil
end

M.entry = function(cs, id)
  cs.lessons[id] = cs.lessons[id] or { unlocked = false, passed = false, attempts = 0 }
  return cs.lessons[id]
end

-- the first lesson is always open; with lock = false every lesson is
M.is_unlocked = function(cs, curriculum, id, lock)
  if lock == false then
    return curriculum.by_id[id] ~= nil
  end

  local lesson = curriculum.by_id[id]
  if not lesson then
    return false
  end

  local entry = cs.lessons[id]
  return lesson.index == 1 or (entry ~= nil and entry.unlocked == true)
end

-- first lesson not passed yet, or the last lesson when everything is passed.
-- Progress for lessons that are no longer in the curriculum (disabled units) is kept but ignored.
M.current = function(cs, curriculum)
  for _, lesson in ipairs(curriculum.lessons) do
    local entry = cs.lessons[lesson.id]
    if not (entry and entry.passed) then
      return lesson.id
    end
  end
  return curriculum.lessons[#curriculum.lessons].id
end

-------------------------------- scoring --------------------------------

-- min_accuracy / min_wpm for a unit, with the per unit overrides applied
M.thresholds = function(cfg, kind)
  local override = (cfg.thresholds or {})[kind] or {}
  return {
    min_accuracy = override.min_accuracy or cfg.min_accuracy,
    min_wpm = override.min_wpm or cfg.min_wpm,
  }
end

-- 0 = failed, 1 = passed, 2 and 3 = cfg.stars[1] and cfg.stars[2] reached
M.stars = function(result, cfg, kind)
  local t = M.thresholds(cfg, kind)
  if result.accuracy < t.min_accuracy or result.wpm < t.min_wpm then
    return 0
  end

  local stars = 1
  for i, s in ipairs(cfg.stars or {}) do
    if result.accuracy >= s.accuracy and result.wpm >= s.wpm then
      stars = i + 1
    else
      break
    end
  end
  return stars
end

-- combine the results of a lesson's steps into one result
-- steps: list of { correct = chars typed right, total = chars in the text, secs, misses = { key = count } }
M.aggregate = function(steps)
  local correct, total, secs, misses = 0, 0, 0, {}

  for _, s in ipairs(steps) do
    correct = correct + s.correct
    total = total + s.total
    secs = secs + s.secs
    for k, n in pairs(s.misses or {}) do
      misses[k] = (misses[k] or 0) + n
    end
  end

  return {
    wpm = secs > 0 and math.floor((correct / 5) / secs * 60) or 0,
    accuracy = total > 0 and math.floor(correct / total * 100) or 0,
    secs = secs,
    key_misses = misses,
  }
end

local function is_better(a, b)
  if not b then
    return true
  end
  if a.stars ~= b.stars then
    return a.stars > b.stars
  end
  if a.wpm ~= b.wpm then
    return a.wpm > b.wpm
  end
  return a.accuracy > b.accuracy
end

-- record a finished lesson. result: from aggregate(). cfg: config.lessons
-- returns { stars, passed, new_best, unlocked = id of a newly unlocked lesson or nil, current }
M.record = function(cs, curriculum, id, result, cfg)
  local lesson = assert(curriculum.by_id[id], "typr: unknown lesson " .. tostring(id))
  local entry = M.entry(cs, id)

  local stars = M.stars(result, cfg, lesson.kind)
  local scored = { wpm = result.wpm, accuracy = result.accuracy, stars = stars }

  entry.unlocked = true
  entry.attempts = (entry.attempts or 0) + 1
  entry.last_played = os.time()
  entry.total_secs = (entry.total_secs or 0) + (result.secs or 0) -- missing in older files: 0
  entry.key_misses = result.key_misses or {}

  local new_best = is_better(scored, entry.best)
  if new_best then
    entry.best = scored
  end

  local unlocked
  if stars > 0 then
    entry.passed = true

    local next_lesson = curriculum.lessons[lesson.index + 1]
    if next_lesson then
      local next_entry = M.entry(cs, next_lesson.id)
      if not next_entry.unlocked then
        next_entry.unlocked = true
        unlocked = next_lesson.id
      end
    end
  end

  cs.current = M.current(cs, curriculum)

  return { stars = stars, passed = stars > 0, new_best = new_best, unlocked = unlocked, current = cs.current }
end

-- stars of the best attempt, 0 when never passed
M.best_stars = function(cs, id)
  local entry = cs.lessons[id]
  return entry and entry.best and entry.best.stars or 0
end

return M
