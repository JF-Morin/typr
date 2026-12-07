-- Lesson progress: file load/save, stars, unlocking, best results, corrupt files.
-- run from the repo root: nvim --headless -u NONE --cmd "set rtp+=." -l tests/progress.lua <tmpdir>
local tmpdir = arg[1]
local P = require "typr.lessons.progress"
local C = require "typr.lessons.curriculum"
local state = require "typr.state"
local cfg = state.config.lessons -- real defaults: 94% / 15 wpm, stars 97/25 and 99/35, symbols min_wpm 10

local fails = 0
local function check(name, cond, extra)
  print((cond and "PASS " or "FAIL ") .. name .. (extra ~= nil and ("  " .. vim.inspect(extra)) or ""))
  if not cond then
    fails = fails + 1
  end
end

local full = { letters = true, capitals = true, punctuation = true, numbers = true, symbols = true }
local q = C.build { order = "layout", kblayout = "qwerty", units = full }
local f = C.build { order = "frequency", kblayout = "qwerty", units = full }

-- load: missing file
local path = tmpdir .. "/sub/typrlessons"
local data, warn = P.load(path)
check("missing file -> fresh, no warning", data.version == 1 and next(data.curricula) == nil and warn == nil)

-- curriculum state
local cs = P.get(data, q)
check("first lesson current", cs.current == "letters-1")
check("first lesson unlocked", P.is_unlocked(cs, q, "letters-1", true))
check("second locked", not P.is_unlocked(cs, q, "letters-2", true))
check("lock=false: all open", P.is_unlocked(cs, q, "symbols-review", false))
check("unknown id never unlocked", not P.is_unlocked(cs, q, "nope", false))

-- thresholds / stars
check("thresholds default", vim.deep_equal(P.thresholds(cfg, "letters"), { min_accuracy = 94, min_wpm = 15 }))
check("thresholds symbols override", vim.deep_equal(P.thresholds(cfg, "symbols"), { min_accuracy = 94, min_wpm = 10 }))
check("fail on accuracy", P.stars({ accuracy = 93, wpm = 50 }, cfg, "letters") == 0)
check("fail on wpm", P.stars({ accuracy = 100, wpm = 14 }, cfg, "letters") == 0)
check("1 star at the bar", P.stars({ accuracy = 94, wpm = 15 }, cfg, "letters") == 1)
check("2 stars", P.stars({ accuracy = 97, wpm = 25 }, cfg, "letters") == 2)
check("3 stars", P.stars({ accuracy = 99, wpm = 35 }, cfg, "letters") == 3)
check("fast but 98% = 2 stars", P.stars({ accuracy = 98, wpm = 80 }, cfg, "letters") == 2)
check("symbols pass at 10 wpm", P.stars({ accuracy = 95, wpm = 10 }, cfg, "symbols") == 1)

-- aggregate
local agg = P.aggregate {
  { correct = 50, total = 52, secs = 10, misses = { f = 1, j = 1 } },
  { correct = 100, total = 104, secs = 20, misses = { j = 2, d = 2 } },
}
check("aggregate wpm = 150/5/30*60 = 60", agg.wpm == 60, agg.wpm)
check("aggregate accuracy = floor(150/156*100) = 96", agg.accuracy == 96, agg.accuracy)
check("aggregate misses summed", vim.deep_equal(agg.key_misses, { f = 1, j = 3, d = 2 }), agg.key_misses)
check("aggregate zero secs", P.aggregate({ { correct = 0, total = 0, secs = 0 } }).wpm == 0)

-- record: fail
local r = P.record(cs, q, "letters-1", { wpm = 10, accuracy = 90, key_misses = { f = 2 } }, cfg)
check("fail: 0 stars, not passed, no unlock", r.stars == 0 and not r.passed and r.unlocked == nil, r)
check("fail: stays current", cs.current == "letters-1" and r.current == "letters-1")
check(
  "fail: attempts / misses stored",
  cs.lessons["letters-1"].attempts == 1 and cs.lessons["letters-1"].key_misses.f == 2
)
check("fail: best stored with 0 stars", cs.lessons["letters-1"].best.stars == 0 and r.new_best)
check("fail: next still locked", not P.is_unlocked(cs, q, "letters-2", true))

check("fail: time recorded (no secs given = 0)", cs.lessons["letters-1"].total_secs == 0)

-- record: pass
r = P.record(cs, q, "letters-1", { wpm = 26, accuracy = 98, key_misses = {} }, cfg)
check("pass: 2 stars, unlocks letters-2", r.stars == 2 and r.passed and r.unlocked == "letters-2" and r.new_best, r)
check("pass: current moves on", cs.current == "letters-2")
check("pass: next unlocked", P.is_unlocked(cs, q, "letters-2", true))
check("pass: misses replaced by last attempt", next(cs.lessons["letters-1"].key_misses) == nil)

local before_secs = cs.lessons["letters-1"].total_secs
P.record(cs, q, "letters-1", { wpm = 1, accuracy = 1, secs = 42 }, cfg)
check("time in lesson accumulates", cs.lessons["letters-1"].total_secs == before_secs + 42)

-- replay passed lesson worse: best kept, still passed, no new unlock, current unchanged
r = P.record(cs, q, "letters-1", { wpm = 16, accuracy = 95 }, cfg)
check("worse replay: best kept", not r.new_best and cs.lessons["letters-1"].best.stars == 2 and r.unlocked == nil, r)
check("worse replay: current unchanged", cs.current == "letters-2")
r = P.record(cs, q, "letters-1", { wpm = 10, accuracy = 50 }, cfg)
check("failed replay: stays passed", cs.lessons["letters-1"].passed and P.best_stars(cs, "letters-1") == 2)

-- same stars, faster = new best
r = P.record(cs, q, "letters-1", { wpm = 30, accuracy = 97 }, cfg)
check("same stars faster: new best", r.new_best and cs.lessons["letters-1"].best.wpm == 30)

-- last lesson: no next
local last = q.lessons[#q.lessons].id
r = P.record(cs, q, last, { wpm = 40, accuracy = 100 }, cfg)
check("last lesson: no unlock", r.passed and r.unlocked == nil)
check("current = first unpassed still", cs.current == "letters-2")

-- separate progress per curriculum
local fs = P.get(data, f)
check("frequency curriculum separate", fs ~= cs and fs.current == "letters-1" and next(fs.lessons) == nil)

-- save / load round trip (creates the missing directory)
P.save(path, data)
check("saved, no tmp left", vim.uv.fs_stat(path) ~= nil and vim.uv.fs_stat(path .. ".tmp") == nil)
local loaded, w2 = P.load(path)
check("round trip", w2 == nil and vim.deep_equal(loaded.curricula[q.key].lessons, cs.lessons), w2)
local cs2 = P.get(loaded, q)
check("round trip: current recomputed", cs2.current == "letters-2")
check(
  "round trip: unlocks kept",
  P.is_unlocked(cs2, q, "letters-2", true) and not P.is_unlocked(cs2, q, "letters-3", true)
)
-- empty key_misses table comes back as [] -> {} : still usable as a map
cs2.lessons["letters-1"].key_misses.x = 1
check("decoded empty table usable as map", cs2.lessons["letters-1"].key_misses.x == 1)

-- disabled units: progress of hidden lessons kept, current skips to the new first lesson
local nolet = C.build { order = "layout", kblayout = "qwerty", units = { letters = false } }
local key_before = nolet.key
check("disabling units keeps same key (same progress)", key_before == q.key)
local cs3 = P.get(loaded, nolet)
check(
  "letters disabled: current = capitals-1 (open)",
  cs3.current == "capitals-1" and P.is_unlocked(cs3, nolet, "capitals-1", true)
)
check("letters disabled: letters progress kept", cs3.lessons["letters-1"].passed)

-- reset
P.reset(loaded, q)
check("reset clears curriculum", loaded.curricula[q.key] == nil and P.get(loaded, q).current == "letters-1")

-- corrupt file: moved aside, fresh data, warning
local bad = tmpdir .. "/bad"
local fh = io.open(bad, "w")
fh:write "{not json"
fh:close()
local d3, w3 = P.load(bad)
check("corrupt: fresh data + warning", next(d3.curricula) == nil and w3 and w3:match "typr:", w3)
check("corrupt: moved to .corrupt", vim.uv.fs_stat(bad) == nil and vim.uv.fs_stat(bad .. ".corrupt") ~= nil)
-- valid JSON, wrong shape
fh = io.open(bad, "w")
fh:write "[1,2]"
fh:close()
local _, w4 = P.load(bad)
check("wrong shape treated as corrupt", w4 ~= nil)

-- unknown lesson
check("record unknown lesson errors", not pcall(P.record, cs, q, "nope", { wpm = 1, accuracy = 1 }, cfg))

print(fails == 0 and "ALL PASSED" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
