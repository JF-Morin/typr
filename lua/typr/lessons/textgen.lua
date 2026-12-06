-- Generates the text for one step of a lesson. Every generated character is in the
-- lesson's allowed set (plus space): tokens that break this are counted in M.rejected
-- and dropped, so a non-zero count is a bug.

local M = {}

local base_words = require "typr.constants.words"
local lesson_words = require "typr.constants.lesson_words"
local snippets = require "typr.constants.code_snippets"
local phrases = require "typr.constants.phrases"

M.rejected = 0

local punctuation = {}
for c in (".,;:'\"?!-"):gmatch "." do
  punctuation[c] = true
end

local openers = { ["("] = ")", ["["] = "]", ["{"] = "}", ["<"] = ">" }
local closers = {}
for k, v in pairs(openers) do
  closers[v] = k
end

-- marks typed after a word: "word." / prefix marks: "#word" / joining marks: "a-b"
local suffix_marks =
  { ["."] = true, [","] = true, [";"] = true, [":"] = true, ["?"] = true, ["!"] = true, ["%"] = true }
local prefix_marks = { ["@"] = true, ["#"] = true, ["$"] = true, ["~"] = true }

M.classify = function(k)
  if k:match "^%l$" then
    return "letters"
  elseif k:match "^%u$" then
    return "capitals"
  elseif k:match "^%d$" then
    return "numbers"
  elseif punctuation[k] then
    return "punctuation"
  end
  return "symbols"
end

M.is_allowed = function(str, set)
  for i = 1, #str do
    local c = str:sub(i, i)
    if c ~= " " and not set[c] then
      return false
    end
  end
  return true
end

-------------------------------- word sources --------------------------------

local all_words

local function get_all_words()
  if not all_words then
    local seen = {}
    all_words = {}
    for _, list in ipairs { base_words, lesson_words.words } do
      for _, w in ipairs(list) do
        if not seen[w] and w:match "^%l+$" then
          seen[w] = true
          table.insert(all_words, w)
        end
      end
    end
  end
  return all_words
end

local function filter(list, set)
  return vim.tbl_filter(function(w)
    return M.is_allowed(w, set)
  end, list)
end

-------------------------------- context --------------------------------

local function new_ctx(lesson, opts)
  local rng = opts.rng or math.random
  local ctx = {
    lesson = lesson,
    set = lesson.allowed_set,
    -- rand(m, n): integer in [m, n]; rand(): float in [0, 1)
    rand = function(m, n)
      if m then
        return rng(m, n)
      end
      return rng()
    end,
    chance = function(p)
      return rng() < p
    end,
    adaptive = opts.adaptive ~= false,
    misses = opts.key_misses or {},
    char_accuracy = opts.char_accuracy or {},
    min_pool = opts.min_word_pool or 15,
  }

  local focus = lesson.review and lesson.review_keys or lesson.new_keys
  ctx.focus = focus
  ctx.focus_set = {}
  for _, k in ipairs(focus) do
    ctx.focus_set[k] = true
  end

  -- allowed keys grouped by kind, e.g. ctx.by_kind.letters = { "f", "j", ... }
  ctx.by_kind = { letters = {}, capitals = {}, numbers = {}, punctuation = {}, symbols = {} }
  for _, k in ipairs(lesson.allowed) do
    table.insert(ctx.by_kind[M.classify(k)], k)
  end

  ctx.unit_keys = ctx.by_kind[lesson.kind]
  ctx.letters = ctx.by_kind.letters

  return ctx
end

-- how often a key should appear: new keys (or the unit's keys in a review) most,
-- then, when adaptive, keys missed last attempt and keys with low overall accuracy
local function key_weight(ctx, k)
  local w = 1

  if ctx.focus_set[k] then
    w = w * (ctx.lesson.review and 2 or 3)
  end

  if ctx.adaptive then
    if (ctx.misses[k] or 0) > 0 then
      w = w * 2
    end
    local acc = ctx.char_accuracy[k]
    if acc and acc < 90 then
      w = w * 1.5
    end
  end

  return w
end

local function pick(ctx, items, weight_fn)
  if #items == 0 then
    return nil
  end

  local total = 0
  local weights = {}
  for i, item in ipairs(items) do
    weights[i] = weight_fn and weight_fn(item) or 1
    total = total + weights[i]
  end

  local roll = ctx.rand() * total
  for i, w in ipairs(weights) do
    roll = roll - w
    if roll <= 0 then
      return items[i]
    end
  end
  return items[#items]
end

local function pick_key(ctx, keys)
  return pick(ctx, keys, function(k)
    return key_weight(ctx, k)
  end)
end

-------------------------------- building blocks --------------------------------

-- random group of keys, never 3 identical keys in a row; `must` keys: at least one is included
local function group(ctx, keys, min, max, must)
  local len = ctx.rand(min, max)
  local result = {}

  for i = 1, len do
    local k = pick_key(ctx, keys)
    for _ = 1, 5 do
      if not (i > 2 and result[i - 1] == k and result[i - 2] == k) then
        break
      end
      k = pick_key(ctx, keys)
    end
    result[i] = k
  end

  if must and #must > 0 then
    local has = false
    for _, k in ipairs(result) do
      if vim.tbl_contains(must, k) then
        has = true
        break
      end
    end
    if not has then
      result[ctx.rand(1, #result)] = pick_key(ctx, must)
    end
  end

  return table.concat(result)
end

local function word_pool(ctx)
  if ctx.pool then
    return ctx.pool
  end

  local words = filter(get_all_words(), ctx.set)
  ctx.pool = {}
  for _, w in ipairs(words) do
    -- each distinct emphasised letter in the word raises its chances
    local score, seen = 1, {}
    for c in w:gmatch "." do
      if not seen[c] then
        seen[c] = true
        score = score + (key_weight(ctx, c) - 1)
      end
    end
    table.insert(ctx.pool, { w, score })
  end

  return ctx.pool
end

local function pseudo_word(ctx)
  local must = vim.tbl_filter(function(k)
    return k:match "^%l$" ~= nil
  end, ctx.focus)
  return group(ctx, ctx.letters, 2, 6, must)
end

-- a real word when enough match the allowed letters, otherwise more and more pseudo-words
local function word(ctx, max_len)
  local pool = word_pool(ctx)
  if max_len then
    pool = vim.tbl_filter(function(x)
      return #x[1] <= max_len
    end, pool)
  end

  local real_share = math.min(1, #pool / ctx.min_pool)
  if #pool > 0 and ctx.chance(real_share) then
    return pick(ctx, pool, function(x)
      return x[2]
    end)[1]
  end

  return pseudo_word(ctx)
end

local function contraction_pool(ctx)
  if not ctx.contractions then
    ctx.contractions = filter(lesson_words.contractions, ctx.set)
  end
  return ctx.contractions
end

local function capitalize(w)
  return w:sub(1, 1):upper() .. w:sub(2)
end

-- add a punctuation mark or symbol to a word in the way it is normally typed
local function decorate(ctx, mark, base)
  local set = ctx.set

  if openers[mark] then
    return mark .. base .. (set[openers[mark]] and openers[mark] or "")
  elseif closers[mark] then
    return (set[closers[mark]] and closers[mark] or "") .. base .. mark
  elseif suffix_marks[mark] then
    return base .. mark
  elseif prefix_marks[mark] then
    return mark .. base
  elseif mark == "'" then
    local contr = contraction_pool(ctx)
    if #contr > 0 and ctx.chance(0.5) then
      return pick(ctx, contr)
    end
    return set.s and (base .. "'s") or ("'" .. base .. "'")
  elseif mark == '"' or mark == "`" then
    return mark .. base .. mark
  end

  -- joining marks: - = + * / _ & | ^ \
  return base .. mark .. word(ctx, 4)
end

local function number(ctx, digits, min, max)
  local n = group(ctx, digits, min, max)
  if ctx.set["."] and ctx.chance(0.1) then
    n = n .. "." .. group(ctx, digits, 1, 2)
  end
  return n
end

-------------------------------- step generators --------------------------------
-- each returns a list of tokens (one token, or the words of a sentence)

local drill = {
  letters = function(ctx)
    if ctx.chance(0.4) then
      return string.rep(pick_key(ctx, ctx.focus), 3)
    end
    return group(ctx, ctx.focus, 3, 5)
  end,

  capitals = function(ctx)
    return pick_key(ctx, ctx.focus) .. group(ctx, ctx.letters, 1, 3)
  end,

  punctuation = function(ctx)
    return decorate(ctx, pick_key(ctx, ctx.focus), group(ctx, ctx.letters, 2, 3))
  end,

  numbers = function(ctx)
    return group(ctx, ctx.focus, 2, 4)
  end,

  symbols = function(ctx)
    if ctx.chance(0.4) then
      return group(ctx, ctx.focus, 2, 3)
    end
    return decorate(ctx, pick_key(ctx, ctx.focus), group(ctx, ctx.letters, 2, 3))
  end,
}

local combos = {
  letters = function(ctx)
    return group(ctx, ctx.letters, 2, 5, ctx.focus)
  end,

  -- a short word starting with one of the unlocked capitals
  capitals = function(ctx)
    local cap = pick_key(ctx, ctx.unit_keys)
    local lower = cap:lower()
    local starting = vim.tbl_filter(function(x)
      return #x[1] <= 5 and x[1]:sub(1, 1) == lower
    end, word_pool(ctx))

    if #starting > 0 then
      return capitalize(pick(ctx, starting, function(x)
        return x[2]
      end)[1])
    end
    return cap .. group(ctx, ctx.letters, 1, 3)
  end,

  punctuation = function(ctx)
    return decorate(ctx, pick_key(ctx, ctx.unit_keys), word(ctx, 5))
  end,

  numbers = function(ctx)
    return group(ctx, ctx.unit_keys, 2, 4, ctx.focus)
  end,

  symbols = function(ctx)
    return decorate(ctx, pick_key(ctx, ctx.unit_keys), word(ctx, 5))
  end,
}

local function snippet_pool(ctx)
  if not ctx.snippets then
    ctx.snippets = vim.tbl_filter(function(s)
      if not M.is_allowed(s, ctx.set) then
        return false
      end
      for _, k in ipairs(ctx.unit_keys) do
        if s:find(k, 1, true) then
          return true
        end
      end
      return false
    end, snippets)
  end
  return ctx.snippets
end

local function proper_pool(ctx)
  if not ctx.proper then
    ctx.proper = filter(lesson_words.proper, ctx.set)
  end
  return ctx.proper
end

local words = {
  letters = function(ctx)
    return word(ctx)
  end,

  capitals = function(ctx)
    local names = proper_pool(ctx)
    if #names > 0 and ctx.chance(0.15) then
      return pick(ctx, names, function(n)
        return key_weight(ctx, n:sub(1, 1))
      end)
    end

    local w = word(ctx)
    local cap = w:sub(1, 1):upper()
    -- capitalise words starting with a new capital more often
    local p = ctx.focus_set[cap] and 0.8 or 0.35
    if ctx.set[cap] and ctx.chance(p) then
      return capitalize(w)
    end
    return w
  end,

  punctuation = function(ctx)
    local contr = contraction_pool(ctx)
    if #contr > 0 and ctx.chance(0.1) then
      return pick(ctx, contr)
    end
    local w = word(ctx)
    if ctx.chance(0.4) then
      return decorate(ctx, pick_key(ctx, ctx.unit_keys), w)
    end
    return w
  end,

  numbers = function(ctx)
    if ctx.chance(0.35) then
      return number(ctx, ctx.unit_keys, 1, 4)
    end
    return word(ctx)
  end,

  symbols = function(ctx)
    local snips = snippet_pool(ctx)
    if #snips > 0 and ctx.chance(0.35) then
      return pick(ctx, snips, function(s)
        for _, k in ipairs(ctx.focus) do
          if s:find(k, 1, true) then
            return 3
          end
        end
        return 1
      end)
    end
    if ctx.chance(0.45) then
      return decorate(ctx, pick_key(ctx, ctx.unit_keys), word(ctx))
    end
    return word(ctx)
  end,
}

-- whole phrases only in review lessons, and only those practising at least one key of the unit
local function phrase_pool(ctx)
  if not ctx.phrases then
    ctx.phrases = {}
    if ctx.lesson.review then
      ctx.phrases = vim.tbl_filter(function(p)
        if not M.is_allowed(p, ctx.set) then
          return false
        end
        for _, k in ipairs(ctx.focus) do
          if p:find(k, 1, true) then
            return true
          end
        end
        return false
      end, phrases)
    end
  end
  return ctx.phrases
end

-- end marks available in this lesson, "." most common
local function end_mark(ctx)
  local marks = vim.tbl_filter(function(m)
    return ctx.set[m]
  end, { ".", ".", ".", "?", "!" })
  if #marks == 0 then
    return ""
  end
  local m = pick(ctx, marks, function(x)
    return ctx.focus_set[x] and 3 or 1
  end)
  return m
end

local function sentence(ctx)
  local kind = ctx.lesson.kind

  -- letters only: no capitals or punctuation unlocked yet, a plain stream of words
  if kind == "letters" then
    return { word(ctx) }
  end

  local ph = phrase_pool(ctx)
  if #ph > 0 and ctx.chance(0.25) then
    return vim.split(pick(ctx, ph), " ", { trimempty = true })
  end

  local tokens = {}
  local n = ctx.rand(4, 9)
  for i = 1, n do
    local t = words[kind](ctx)
    -- the sentence end gets its own mark
    if i == n then
      t = t:gsub("[%.%?!,;:]+$", "")
      if t == "" then
        t = word(ctx)
      end
    elseif ctx.set[","] and ctx.chance(0.12) and not t:match "%p$" then
      t = t .. ","
    end
    tokens[i] = t
  end

  local first = tokens[1]:sub(1, 1)
  if first:match "%l" and ctx.set[first:upper()] then
    tokens[1] = capitalize(tokens[1])
  end

  tokens[n] = tokens[n] .. end_mark(ctx)
  return tokens
end

M.steps = {
  drill = function(ctx)
    return { drill[ctx.lesson.kind](ctx) }
  end,
  combos = function(ctx)
    return { combos[ctx.lesson.kind](ctx) }
  end,
  words = function(ctx)
    return { words[ctx.lesson.kind](ctx) }
  end,
  test = sentence,
}

-------------------------------- lines --------------------------------

-- fill `count` lines of at most `width` chars (including the trailing space typr expects on
-- every line but the last) with tokens from `next_tokens`
local function fill_lines(ctx, next_tokens, count, width)
  local lines = {}
  local queue = {}

  local function next_token()
    for _ = 1, 100 do
      if #queue == 0 then
        queue = next_tokens(ctx)
      end
      local t = table.remove(queue, 1)
      if t and t ~= "" and #t < width then
        if M.is_allowed(t, ctx.set) then
          return t
        end
        M.rejected = M.rejected + 1
      end
    end
    error "typr: lesson text generator produced no usable text"
  end

  local pending
  for i = 1, count do
    local parts, len = {}, 0

    while true do
      pending = pending or next_token()
      local extra = (#parts > 0 and 1 or 0) + #pending
      if len + extra + 1 > width then
        break
      end
      table.insert(parts, pending)
      len = len + extra
      pending = nil
    end

    local line = table.concat(parts, " ")
    if i < count then
      line = line .. " "
    end
    lines[i] = line
  end

  return lines
end

-- lesson: from curriculum.build; step: "drill" | "combos" | "words" | "test"
-- opts: { lines = 2, width = 76, rng = math.random, adaptive = true,
--         key_misses = {}, char_accuracy = {}, min_word_pool = 15 }
M.generate = function(lesson, step, opts)
  opts = opts or {}
  local gen = M.steps[step]
  if not gen then
    error(("typr: unknown lesson step %q"):format(tostring(step)))
  end

  local ctx = new_ctx(lesson, opts)
  return fill_lines(ctx, gen, opts.lines or 2, opts.width or 76)
end

return M
