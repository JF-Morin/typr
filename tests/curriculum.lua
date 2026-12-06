-- Lesson curriculum for every layout and order, custom orders, disabled units, config errors.
-- run from the repo root: nvim --headless -u NONE --cmd "set rtp+=." -l tests/curriculum.lua
local C = require "typr.lessons.curriculum"
local kblayouts = require "typr.constants.kblayouts"

local fails = 0
local function check(name, cond, extra)
  if not cond then
    fails = fails + 1
    print("FAIL " .. name .. (extra and ("  " .. vim.inspect(extra)) or ""))
  end
end

local function show(c)
  print("== " .. c.key .. " (" .. #c.lessons .. " lessons)")
  for _, u in ipairs(c.units) do
    local parts = {}
    for _, l in ipairs(u.lessons) do
      table.insert(parts, l.id .. "[" .. l.title .. "]")
    end
    print("  " .. u.title .. ": " .. table.concat(parts, "  "))
  end
end

local function invariants(c, label)
  local ids, taught_letters, prev_allowed = {}, {}, 0
  for _, l in ipairs(c.lessons) do
    check(label .. ": unique id " .. l.id, not ids[l.id])
    ids[l.id] = true
    check(label .. ": index", c.lessons[l.index] == l and c.by_id[l.id] == l)
    check(label .. ": allowed only grows at " .. l.id, #l.allowed >= prev_allowed)
    prev_allowed = #l.allowed
    for _, k in ipairs(l.new_keys) do
      check(label .. ": new key in allowed " .. l.id .. " " .. k, l.allowed_set[k])
      if l.kind == "letters" then
        check(label .. ": letter taught once " .. k, not taught_letters[k])
        taught_letters[k] = true
      end
    end
    check(label .. ": steps " .. l.id, #l.steps == (l.review and 2 or 4))
    check(label .. ": review has keys " .. l.id, not l.review or #l.review_keys > 0)
  end
  local n = 0
  for _ in pairs(taught_letters) do
    n = n + 1
  end
  check(label .. ": all 26 letters taught", n == 26, n)
  local last = c.lessons[#c.lessons].allowed_set
  for _, k in ipairs { "A", "Z", ".", "'", '"', "0", "9", "(", "\\", "`", "~" } do
    check(label .. ": final allowed has " .. k, last[k])
  end
end

local full = { letters = true, capitals = true, punctuation = true, numbers = true, symbols = true }

local q = C.build { order = "layout", kblayout = "qwerty", units = full }
show(q)
local f = C.build { order = "frequency", kblayout = "qwerty", units = full }
show(f)
show(C.build { order = "layout", kblayout = "colemak_dh", units = full })

for name in pairs(kblayouts) do
  invariants(C.build { order = "layout", kblayout = name, units = full }, "layout:" .. name)
  invariants(C.build { order = "frequency", kblayout = name, units = full }, "frequency:" .. name)
end

-- expected qwerty letter lessons
local titles = {}
for _, l in ipairs(q.lessons) do
  if l.kind == "letters" and not l.review then
    table.insert(titles, l.title)
  end
end
check("qwerty letter order", table.concat(titles, "|") == "F J|D K|S L|A G H|R U|E I|W O|Q P|T Y|V M|C X|Z B N", titles)
check(
  "qwerty capitals left first",
  q.by_id["capitals-1"].new_keys[1] == "F" and vim.tbl_contains(q.by_id["capitals-1"].new_keys, "Q")
)
check(
  "qwerty capitals right",
  vim.tbl_contains(q.by_id["capitals-2"].new_keys, "J") and not vim.tbl_contains(q.by_id["capitals-2"].new_keys, "F")
)
check("first lesson allowed = f j", vim.deep_equal(q.lessons[1].allowed, { "f", "j" }))
check("next()", C.next(q, "letters-1").id == "letters-2" and C.next(q, q.lessons[#q.lessons].id) == nil)
check("keys", q.key == "layout:qwerty" and f.key == "frequency:any")

-- custom order: duplicates skipped, missing letters appended
local cu = C.build { order = { "fj", "jd", "k" }, kblayout = "qwerty", units = full }
invariants(cu, "custom")
check(
  "custom first lessons",
  vim.deep_equal(cu.lessons[1].new_keys, { "f", "j" }) and vim.deep_equal(cu.lessons[2].new_keys, { "d" }),
  cu.lessons[2].new_keys
)
check("custom key", cu.key == "custom:fj,jd,k")

-- custom kblayout table missing letters
local partial = C.build { order = "layout", kblayout = { { "q", "w", "e" }, { "a", "s", "d", "f" }, {} }, units = full }
invariants(partial, "partial layout")
check("partial layout key", partial.key == "layout:custom")

-- disabled units: removed, but their keys stay allowed later
local nolet = C.build { order = "layout", kblayout = "qwerty", units = { letters = false } }
check("letters disabled: starts at capitals", nolet.lessons[1].id == "capitals-1", nolet.lessons[1].id)
check("letters disabled: letters still allowed", nolet.lessons[1].allowed_set.a and nolet.lessons[1].allowed_set.z)
local onlysym = C.build {
  order = "layout",
  kblayout = "qwerty",
  units = { letters = false, capitals = false, punctuation = false, numbers = false },
}
check("only symbols", onlysym.lessons[1].id == "symbols-1" and onlysym.lessons[1].allowed_set["7"])

-- errors
for label, opts in pairs {
  ["bad order"] = { order = "qwerty" },
  ["bad layout"] = { kblayout = "nope" },
  ["empty custom"] = { order = {} },
  ["non-string custom"] = { order = { 1 } },
  ["all disabled"] = {
    units = { letters = false, capitals = false, punctuation = false, numbers = false, symbols = false },
  },
} do
  local ok, err = pcall(C.build, opts)
  check("error: " .. label, not ok and tostring(err):match "typr:", err)
  if not ok then
    print("  error " .. label .. ": " .. tostring(err):gsub("^.-typr:", "typr:"))
  end
end

-- from_config with typr's real defaults
local state = require "typr.state"
local dc = C.from_config(state.config)
check("from_config defaults", dc.key == "layout:qwerty" and #dc.lessons == #q.lessons)

print(fails == 0 and "ALL PASSED" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
