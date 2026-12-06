-- Lesson text: allowed-keys invariant for every lesson x step x layout x order, line format,
-- new key emphasis, adaptive weighting. TYPR_TEST_VERBOSE=1 prints sample text.
-- run from the repo root: nvim --headless -u NONE --cmd "set rtp+=." -l tests/textgen.lua [samples per step, default 3]
local C = require "typr.lessons.curriculum"
local T = require "typr.lessons.textgen"
local LW = require "typr.constants.lesson_words"
local snippets = require "typr.constants.code_snippets"
local kblayouts = require "typr.constants.kblayouts"
local state = require "typr.state"

local SAMPLES = tonumber(arg[1]) or 3
local WIDTH = 76
local LINES = state.config.lessons.lines

local fails = 0
local function check(name, cond, extra)
  if not cond then
    fails = fails + 1
    if fails <= 30 then
      print("FAIL " .. name .. (extra and ("  " .. vim.inspect(extra)) or ""))
    end
  end
end

-- word lists
for _, w in ipairs(LW.words) do
  check("word format " .. w, w:match "^%l+$" and #w <= 7)
end
for _, w in ipairs(LW.proper) do
  check("proper format " .. w, w:match "^%u%l+$")
end
for _, w in ipairs(LW.contractions) do
  check("contraction format " .. w, w:match "^[%a']+$" and w:find "'")
end
for _, s in ipairs(snippets) do
  check("snippet no space " .. s, not s:find "%s")
end
print(
  ("lesson_words: %d words, %d proper, %d contractions; %d snippets"):format(
    #LW.words,
    #LW.proper,
    #LW.contractions,
    #snippets
  )
)

local function check_lines(label, lesson, lines, n)
  check(label .. ": line count", #lines == n, #lines)
  for i, line in ipairs(lines) do
    check(label .. ": line width", #line <= WIDTH, #line)
    check(label .. ": allowed chars", T.is_allowed(line, lesson.allowed_set), line)
    check(label .. ": no double spaces", not line:find "  ", line)
    check(label .. ": not empty", line:match "%S" ~= nil, line)
    if i < n then
      check(label .. ": trailing space", line:sub(-1) == " " and line:sub(-2, -2) ~= " ", line)
    else
      check(label .. ": no trailing space on last line", line:sub(-1) ~= " ", line)
    end
  end
end

local full = { letters = true, capitals = true, punctuation = true, numbers = true, symbols = true }
math.randomseed(42)
local generated = 0
local t0 = vim.uv.hrtime()

for name in pairs(kblayouts) do
  for _, order in ipairs { "layout", "frequency" } do
    local cur = C.build { order = order, kblayout = name, units = full }
    for _, lesson in ipairs(cur.lessons) do
      for _, step in ipairs(lesson.steps) do
        for s = 1, SAMPLES do
          local label = cur.key .. " " .. lesson.id .. " " .. step
          local lines = T.generate(lesson, step, { lines = LINES[step], width = WIDTH })
          check_lines(label, lesson, lines, LINES[step])
          generated = generated + 1

          -- drills only use the new keys (letters, numbers) / start with one (capitals)
          if step == "drill" and (lesson.kind == "letters" or lesson.kind == "numbers") then
            local text = table.concat(lines):gsub(" ", "")
            for c in text:gmatch "." do
              check(label .. ": drill only new keys", vim.tbl_contains(lesson.new_keys, c), c)
            end
          end
        end
      end
    end
  end
end
print(
  ("generated %d steps in %.0f ms, rejected tokens: %d"):format(generated, (vim.uv.hrtime() - t0) / 1e6, T.rejected)
)
check("no rejected tokens", T.rejected == 0, T.rejected)

-- new keys are emphasised: share of words containing a new key in letters-5 (qwerty: r u)
local q = C.build { order = "layout", kblayout = "qwerty", units = full }
local function share(lesson, keys, opts)
  local hit, total = 0, 0
  for _ = 1, 200 do
    for _, line in ipairs(T.generate(lesson, "words", vim.tbl_extend("force", { lines = 2 }, opts or {}))) do
      for w in line:gmatch "%S+" do
        total = total + 1
        for _, k in ipairs(keys) do
          if w:find(k, 1, true) then
            hit = hit + 1
            break
          end
        end
      end
    end
  end
  return hit / total
end
local l5 = q.by_id["letters-5"]
local s_new = share(l5, l5.new_keys)
print(("letters-5 (%s): %.0f%% of words contain a new key"):format(l5.title, s_new * 100))
check("new keys emphasised", s_new > 0.6, s_new)

-- adaptive: misses on 'g' raise its share; disabled adaptive ignores misses
local base = share(l5, { "g" })
local boosted = share(l5, { "g" }, { key_misses = { g = 3 } })
local off = share(l5, { "g" }, { key_misses = { g = 3 }, adaptive = false })
print(
  ("'g' share: base %.0f%%, missed %.0f%%, missed+adaptive off %.0f%%"):format(base * 100, boosted * 100, off * 100)
)
check("misses boost key", boosted > base * 1.2, { base, boosted })
check("adaptive off ignores misses", off < boosted, { off, boosted })

-- deterministic with a seed
math.randomseed(7)
local a = T.generate(q.by_id["punctuation-2"], "test", { lines = 3 })
math.randomseed(7)
local b = T.generate(q.by_id["punctuation-2"], "test", { lines = 3 })
check("deterministic", vim.deep_equal(a, b))

-- errors
check("unknown step errors", not pcall(T.generate, l5, "nope"))

-- samples to eyeball
math.randomseed(1)
for _, id in
  ipairs(vim.env.TYPR_TEST_VERBOSE and {
    "letters-1",
    "letters-3",
    "letters-review-1",
    "letters-12",
    "capitals-1",
    "capitals-review",
    "punctuation-1",
    "punctuation-3",
    "numbers-1",
    "numbers-review",
    "symbols-1",
    "symbols-4",
    "symbols-review",
  } or {})
do
  local lesson = q.by_id[id]
  print("\n## " .. id .. " (" .. lesson.title .. ")")
  for _, step in ipairs(lesson.steps) do
    local lines = T.generate(lesson, step, { lines = math.min(LINES[step], 2), width = WIDTH })
    print(("  %-6s | %s"):format(step, table.concat(lines, "\n         | ")))
  end
end

print("\n" .. (fails == 0 and "ALL PASSED" or (fails .. " FAILED")))
os.exit(fails == 0 and 0 or 1)
