local M = {}
local state = require "typr.state"
local layout = require "typr.stats.layout"

M.gen_default_stats = function()
  local default_stats = {
    times = 0,
    total_secs = 0,
    wpm = { avg = 0, max = 0, min = 0 },
    rawpm = { avg = 0, max = 0, min = 0 },
    accuracy = 0,
    rawpm_hist = {},
    wpm_hist = {},
    accuracy_hist = {},
    char_accuracy = {},
    char_times = {},
    -- number of saved results that included each char, used to weight the per-key averages
    char_accuracy_counts = {},
    char_times_counts = {},
    char_stats = { all = 0, wrong = 0 },
    word_stats = { all = 0, wrong = 0 },
    test_history = {},
    activity = {},
  }

  for i = 1, 32 do
    if i <= 10 then
      table.insert(default_stats.wpm_hist, 0)
      table.insert(default_stats.accuracy_hist, 0)
    end

    table.insert(default_stats.rawpm_hist, 0)
  end

  for _ = 1, 8 do
    table.insert(default_stats.test_history, { wpm = 0, rawpm = 0, accuracy = 0, time = 0 })
  end

  return default_stats
end

M.save_str_tofile = function(tb)
  local str = "'" .. vim.json.encode(tb) .. "'"

  local data = "return string.dump(function()return" .. str .. "end, true)"
  local path = state.config.stats_filepath
  local file = io.open(path, "wb")
  file:write(loadstring(data)())
  file:close()
end

-- Older stats files have no per-key counts: their averages were weighted by the global test count.
-- char_times was also averaged incorrectly before, so those values get the lowest weight and new results correct them quickly.
local migrate = function(data)
  if not data.char_accuracy_counts and data.char_accuracy then
    data.char_accuracy_counts = {}
    for k in pairs(data.char_accuracy) do
      data.char_accuracy_counts[k] = math.max(data.times or 0, 1)
    end
  end

  if not data.char_times_counts and data.char_times then
    data.char_times_counts = {}
    for k in pairs(data.char_times) do
      data.char_times_counts[k] = 1
    end
  end

  return data
end

M.restore_stats = function()
  local path = state.config.stats_filepath
  local ok, stats = pcall(dofile, path)

  if ok then
    local data = migrate(vim.json.decode(stats))
    -- fill in fields added after the file was written
    state.data = vim.tbl_deep_extend("keep", data, M.gen_default_stats())
  else
    state.data = M.gen_default_stats()
    M.save_str_tofile(state.data)
  end
end

local running_avg = function(avgs, counts, k, v)
  local n = counts[k] or 0
  counts[k] = n + 1
  return ((avgs[k] or 0) * n + v) / (n + 1)
end

-- Per-key results only (accuracy, speed, keystroke totals). Typing lessons save only these.
M.save_key_stats = function(stats)
  local tmp = state.data

  for k, v in pairs(stats.char_accuracy or {}) do
    local avg = running_avg(tmp.char_accuracy, tmp.char_accuracy_counts, k, v)
    tmp.char_accuracy[k] = math.floor(avg + 0.5)
  end

  for k, v in pairs(stats.char_times or {}) do
    tmp.char_times[k] = running_avg(tmp.char_times, tmp.char_times_counts, k, v)
  end

  tmp.char_stats = {
    all = tmp.char_stats.all + stats.char_stats.all,
    wrong = tmp.char_stats.wrong + stats.char_stats.wrong,
  }
end

-- Test-level results: wpm, accuracy, histories, activity. secs: duration of the test
M.save_test_stats = function(stats, secs)
  local tmp = state.data

  tmp.times = tmp.times + 1
  local oldtimes = tmp.times - 1
  local times = tmp.times

  -- calc wpm
  tmp.wpm.avg = ((tmp.wpm.avg * oldtimes) + stats.wpm) / times
  tmp.wpm.avg = math.floor(tmp.wpm.avg)
  tmp.wpm.max = (stats.wpm > tmp.wpm.max and stats.wpm) or tmp.wpm.max

  if tmp.wpm.min == 0 then
    tmp.wpm.min = stats.wpm
  else
    tmp.wpm.min = (stats.wpm < tmp.wpm.min and stats.wpm) or tmp.wpm.min
  end

  table.insert(tmp.wpm_hist, stats.wpm)
  table.remove(tmp.wpm_hist, 1)

  -- calc rawpm
  tmp.rawpm.avg = ((tmp.rawpm.avg * oldtimes) + stats.rawpm) / times
  tmp.rawpm.avg = math.floor(tmp.rawpm.avg)
  tmp.rawpm.max = (stats.rawpm > tmp.rawpm.max and stats.rawpm) or tmp.rawpm.max

  table.insert(tmp.rawpm_hist, stats.rawpm)
  table.remove(tmp.rawpm_hist, 1)

  -- calc accuracy
  table.insert(tmp.accuracy_hist, stats.accuracy)
  table.remove(tmp.accuracy_hist, 1)

  -- accuracy average
  tmp.accuracy = ((tmp.accuracy * oldtimes) + stats.accuracy) / times
  tmp.accuracy = math.floor(tmp.accuracy)

  tmp.total_secs = tmp.total_secs + secs

  tmp.word_stats = {
    all = tmp.word_stats.all + stats.word_stats.all,
    wrong = tmp.word_stats.wrong + stats.word_stats.wrong,
  }

  table.insert(tmp.test_history, {
    wpm = stats.wpm,
    rawpm = stats.rawpm,
    accuracy = stats.accuracy,
    time = secs,
  })

  table.remove(tmp.test_history, 1)

  local date = os.date "%d%m%Y"
  tmp.activity[date] = (tmp.activity[date] or 0) + 1
end

-- save a finished test (stats and duration of a typing session)
M.save = function(stats, secs)
  M.save_key_stats(stats)
  M.save_test_stats(stats, secs)

  stats.char_times = {}
  M.save_str_tofile(state.data)
end

M.init_volt = function()
  require("volt").gen_data {
    { buf = state.statsbuf, layout = layout[state.winlayout], xpad = state.xpad, ns = state.ns },
  }
end

M.make_winconf = function()
  local large_screen = state.h + 10 < vim.o.lines
  local h = large_screen and state.h or vim.o.lines - 7
  local winw = state.w

  if state.winlayout == "horizontal" then
    winw = winw * 2
  end

  return {
    row = large_screen and ((vim.o.lines / 2) - (state.h / 2)) or 2,
    col = (vim.o.columns / 2) - (winw / 2),
    width = winw,
    height = h,
    relative = "editor",
    style = "minimal",
    border = "single",
    zindex = 100,
  }
end

return M
