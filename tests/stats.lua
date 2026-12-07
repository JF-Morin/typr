-- Stats saving: split save(), per-key weighted averages, migration of old files, char_accuracy fix.
-- run from the repo root: nvim --headless -u NONE --cmd "set rtp+=." -l tests/stats.lua <tmpdir>
local tmpdir = arg[1]

-- volt is not installed: stub every module typr requires from it
local stub = setmetatable({}, {
  __index = function()
    return function()
      return {}
    end
  end,
})
for _, m in ipairs { "volt", "volt.ui", "volt.state", "volt.color", "volt.utils" } do
  package.preload[m] = function()
    return stub
  end
end

local fails = 0
local function check(name, cond, extra)
  print((cond and "PASS " or "FAIL ") .. name .. (extra and ("  " .. vim.inspect(extra)) or ""))
  if not cond then
    fails = fails + 1
  end
end

local state = require "typr.state"
local su = require "typr.stats.utils"

-- 1. old-format file: no *_counts fields, missing some newer default fields
local path = tmpdir .. "/typrstats_old"
state.config.stats_filepath = path
local old = su.gen_default_stats()
old.char_accuracy_counts, old.char_times_counts = nil, nil
old.activity = nil
old.times = 4
old.char_accuracy = { a = 80, b = 100 }
old.char_times = { a = 50 }
old.wpm = { avg = 40, max = 50, min = 30 }
su.save_str_tofile(old)

su.restore_stats()
local d = state.data
check(
  "old file: accuracy counts migrated to times",
  d.char_accuracy_counts.a == 4 and d.char_accuracy_counts.b == 4,
  d.char_accuracy_counts
)
check("old file: times counts migrated to 1", d.char_times_counts.a == 1, d.char_times_counts)
check("old file: missing field filled from defaults", type(d.activity) == "table")
check("old file: existing values kept", d.wpm.avg == 40 and d.times == 4)

-- 2. full save (normal test)
local test_stats = {
  wpm = 60,
  rawpm = 65,
  accuracy = 95,
  word_stats = { all = 10, wrong = 1 },
  char_stats = { all = 50, wrong = 3 },
  char_accuracy = { a = 100, c = 50 },
  char_times = { a = 150, c = 200 },
}
su.save(test_stats, 30)
d = state.data
check("save: a accuracy weighted by per-key count (80*4+100)/5=84", d.char_accuracy.a == 84, d.char_accuracy.a)
check("save: new key c takes its first value", d.char_accuracy.c == 50, d.char_accuracy.c)
check("save: untouched key b unchanged", d.char_accuracy.b == 100)
check("save: char_times a = (50*1+150)/2 = 100", d.char_times.a == 100, d.char_times.a)
check("save: char_times new key c = 200", d.char_times.c == 200)
check(
  "save: counts incremented",
  d.char_accuracy_counts.a == 5 and d.char_accuracy_counts.c == 1 and d.char_times_counts.a == 2
)
check("save: times incremented", d.times == 5)
check("save: wpm avg (40*4+60)/5=44", d.wpm.avg == 44, d.wpm.avg)
check("save: wpm_hist appended, length kept", d.wpm_hist[#d.wpm_hist] == 60 and #d.wpm_hist == 10)
check("save: char_stats summed", d.char_stats.all == 50 and d.char_stats.wrong == 3)
check("save: activity recorded", d.activity[os.date "%d%m%Y"] == 1)
check("save: stats.char_times reset", next(test_stats.char_times) == nil)

-- 3. key-only save (what lessons will do)
local before = vim.deepcopy(d)
su.save_key_stats {
  char_stats = { all = 10, wrong = 2 },
  char_accuracy = { c = 100 },
  char_times = { c = 100 },
}
d = state.data
check("key-only: c accuracy (50+100)/2=75", d.char_accuracy.c == 75, d.char_accuracy.c)
check("key-only: char_stats summed", d.char_stats.all == 60 and d.char_stats.wrong == 5)
check("key-only: times untouched", d.times == before.times)
check(
  "key-only: wpm/hist/history/activity untouched",
  vim.deep_equal(d.wpm, before.wpm)
    and vim.deep_equal(d.wpm_hist, before.wpm_hist)
    and vim.deep_equal(d.test_history, before.test_history)
    and vim.deep_equal(d.activity, before.activity)
    and d.total_secs == before.total_secs
    and vim.deep_equal(d.word_stats, before.word_stats)
)

-- 4. round trip through the file
su.save_str_tofile(state.data)
local saved = vim.deepcopy(state.data)
su.restore_stats()
check("round trip: data identical after reload", vim.deep_equal(state.data, saved))

-- 5. missing file -> defaults written
state.config.stats_filepath = tmpdir .. "/typrstats_missing"
su.restore_stats()
check(
  "missing file: defaults with count tables",
  state.data.times == 0 and type(state.data.char_accuracy_counts) == "table"
)
check("missing file: file created", vim.uv.fs_stat(state.config.stats_filepath) ~= nil)

-- 6. char_accuracy includes keys that were always wrong
local sess = require("typr.session").new { name = "test" }
sess.default_lines = { "ab ab" }
sess.ui_lines = { { { "xb xb", "x" } } } -- 'a' never typed correctly
sess:char_accuracy()
local ca = sess.stats.char_accuracy
check("char_accuracy: always-wrong key recorded as 0", ca.a == 0, ca)
check("char_accuracy: correct key 100", ca.b == 100, ca)
check(
  "char_accuracy: char_stats",
  sess.stats.char_stats.all == 5 and sess.stats.char_stats.wrong == 2,
  sess.stats.char_stats
)
check("char_accuracy: misses per key", sess.stats.char_misses.a == 2, sess.stats.char_misses)

print(fails == 0 and "ALL PASSED" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
