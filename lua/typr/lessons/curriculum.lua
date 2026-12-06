-- Builds the lesson curriculum: units -> lessons, each lesson with its new keys and the
-- cumulative set of allowed keys. Pure: depends only on the options passed in.

local M = {}

local kblayouts = require "typr.constants.kblayouts"

M.frequency_order = "etaoinshrdlcumwfgypbvkjxqz"

-- columns in the order fingers learn them: index, middle, ring, pinky, then index reach
local finger_columns = { 4, 7, 3, 8, 2, 9, 1, 10, 5, 6 }

local row_names = { [1] = "Top row", [2] = "Home row", [3] = "Bottom row" }
local row_ids = { [1] = "top", [2] = "home", [3] = "bottom" }
local row_order = { 2, 1, 3 } -- home, top, bottom

local lessons_per_group = 4 -- frequency / custom orders: a review after every 4 lessons

local fixed_units = {
  punctuation = { ". ,", "; :", "' \"", "? ! -" },
  numbers = { "4 7", "3 8", "2 9", "1 0", "5 6" },
  symbols = { "( )", "[ ] { }", "< > =", "+ * / _", "@ # $ %", "^ & ~ | \\ `" },
}

M.steps = {
  lesson = { "drill", "combos", "words", "test" },
  review = { "words", "test" },
}

M.unit_order = { "letters", "capitals", "punctuation", "numbers", "symbols" }

local function chars(str)
  local result = {}
  for c in str:gmatch "%S" do
    table.insert(result, c)
  end
  return result
end

-- split a list of keys into lessons of 2 keys, a trailing single key joins the previous lesson
local function pair_up(keys)
  local groups = {}
  for i = 1, #keys, 2 do
    local group = { keys[i] }
    if keys[i + 1] then
      table.insert(group, keys[i + 1])
    end
    table.insert(groups, group)
  end

  if #groups > 1 and #groups[#groups] == 1 then
    local single = table.remove(groups)[1]
    table.insert(groups[#groups], single)
  end

  return groups
end

local function resolve_layout(kblayout)
  if type(kblayout) == "table" then
    return kblayout, "custom"
  end

  local layout = kblayouts[kblayout]
  if not layout then
    error(("typr: unknown kblayout %q"):format(tostring(kblayout)))
  end

  return layout, kblayout
end

-- letters of the layout not in `seen`, in frequency order
local function missing_letters(seen)
  local result = {}
  for c in M.frequency_order:gmatch "." do
    if not seen[c] then
      table.insert(result, c)
    end
  end
  return result
end

-- hand of each letter from its column in the layout: 1-5 left, the rest right
local function letter_hands(layout)
  local hands = {}

  for _, row in ipairs(layout) do
    for col, key in ipairs(row) do
      if key:match "^%l$" and not hands[key] then
        hands[key] = col <= 5 and "left" or "right"
      end
    end
  end

  -- letters missing from a custom layout: fall back to qwerty
  for _, row in ipairs(kblayouts.qwerty) do
    for col, key in ipairs(row) do
      if key:match "^%l$" and not hands[key] then
        hands[key] = col <= 5 and "left" or "right"
      end
    end
  end

  return hands
end

-- letter groups for each order mode: list of { id, title, lessons = { {keys...}, ... } }
local function letter_groups_layout(layout)
  local groups = {}
  local seen = {}

  for _, r in ipairs(row_order) do
    local row = layout[r] or {}
    local keys = {}

    local columns = vim.deepcopy(finger_columns)
    for col = 11, #row do
      table.insert(columns, col)
    end

    for _, col in ipairs(columns) do
      local key = row[col]
      if key and key:match "^%l$" and not seen[key] then
        seen[key] = true
        table.insert(keys, key)
      end
    end

    if #keys > 0 then
      table.insert(groups, { id = row_ids[r], title = row_names[r], lessons = pair_up(keys) })
    end
  end

  local missing = missing_letters(seen)
  if #missing > 0 then
    table.insert(groups, { id = "extra", title = "Remaining letters", lessons = pair_up(missing) })
  end

  return groups
end

local function chunk_groups(lessons)
  local groups = {}
  for i = 1, #lessons, lessons_per_group do
    local n = #groups + 1
    table.insert(groups, {
      id = tostring(n),
      title = "Letters set " .. n,
      lessons = vim.list_slice(lessons, i, i + lessons_per_group - 1),
    })
  end

  -- a leftover set of 1 lesson joins the previous set instead of getting its own review
  if #groups > 1 and #groups[#groups].lessons == 1 then
    vim.list_extend(groups[#groups - 1].lessons, table.remove(groups).lessons)
  end

  return groups
end

local function letter_groups_frequency()
  local keys = {}
  for c in M.frequency_order:gmatch "." do
    table.insert(keys, c)
  end
  return chunk_groups(pair_up(keys))
end

local function letter_groups_custom(order)
  local lessons = {}
  local seen = {}

  for i, str in ipairs(order) do
    if type(str) ~= "string" then
      error(("typr: lessons.order[%d] must be a string"):format(i))
    end

    local keys = {}
    for _, c in ipairs(chars(str)) do
      if not seen[c] then
        seen[c] = true
        table.insert(keys, c)
      end
    end

    if #keys > 0 then
      table.insert(lessons, keys)
    end
  end

  if #lessons == 0 then
    error "typr: lessons.order must contain at least one key"
  end

  -- letters the custom order does not teach are added at the end so later units stay typeable
  vim.list_extend(lessons, pair_up(missing_letters(seen)))

  return chunk_groups(lessons)
end

-- Curriculum key used to store progress: different orders/layouts keep separate progress.
M.key = function(opts)
  local order = opts.order or "layout"

  if order == "frequency" then
    return "frequency:any"
  elseif type(order) == "table" then
    return "custom:" .. table.concat(order, ",")
  end

  local _, name = resolve_layout(opts.kblayout or "qwerty")
  return "layout:" .. name
end

local function keys_title(keys)
  return table.concat(
    vim.tbl_map(function(k)
      return k:match "^%l$" and k:upper() or k
    end, keys),
    " "
  )
end

-- opts: { order, kblayout, units = { letters = bool, ... } }
-- returns { key, units = { ... }, lessons = { flat list }, by_id = { id -> lesson } }
M.build = function(opts)
  opts = opts or {}
  local order = opts.order or "layout"
  local enabled = opts.units or {}
  local layout = resolve_layout(opts.kblayout or "qwerty")

  local letter_groups
  if order == "layout" then
    letter_groups = letter_groups_layout(layout)
  elseif order == "frequency" then
    letter_groups = letter_groups_frequency()
  elseif type(order) == "table" then
    letter_groups = letter_groups_custom(order)
  else
    error(('typr: lessons.order must be "layout", "frequency" or a list, got %q'):format(tostring(order)))
  end

  -- units as { kind, id, title, groups = { { keys... } as lessons, review = bool } }
  local raw_units = {}

  for _, g in ipairs(letter_groups) do
    table.insert(raw_units, { kind = "letters", id = "letters." .. g.id, title = g.title, lessons = g.lessons })
  end

  local hands = letter_hands(layout)
  local caps = { left = {}, right = {} }
  -- capitals follow the order letters were taught
  for _, g in ipairs(letter_groups) do
    for _, lesson in ipairs(g.lessons) do
      for _, k in ipairs(lesson) do
        if k:match "^%l$" then
          table.insert(caps[hands[k] or "right"], k:upper())
        end
      end
    end
  end

  table.insert(raw_units, {
    kind = "capitals",
    id = "capitals",
    title = "Capitals",
    lessons = { caps.left, caps.right },
    lesson_titles = { "Left-hand capitals", "Right-hand capitals" },
  })

  for _, kind in ipairs { "punctuation", "numbers", "symbols" } do
    table.insert(raw_units, {
      kind = kind,
      id = kind,
      title = kind:sub(1, 1):upper() .. kind:sub(2),
      lessons = vim.tbl_map(chars, fixed_units[kind]),
    })
  end

  -- build lessons; `allowed` is cumulative over every unit, enabled or not, so disabling
  -- a unit (e.g. letters) still lets later units use those keys
  local curriculum = { key = M.key(opts), units = {}, lessons = {}, by_id = {} }
  local allowed = {}
  local counters = {} -- per kind: lesson and review numbers

  local function add_lesson(unit, lesson)
    lesson.unit = unit.id
    lesson.unit_title = unit.title
    lesson.kind = unit.kind
    lesson.allowed = vim.deepcopy(allowed)
    lesson.allowed_set = {}
    for _, k in ipairs(lesson.allowed) do
      lesson.allowed_set[k] = true
    end
    table.insert(unit.lessons, lesson)
  end

  for _, raw in ipairs(raw_units) do
    local unit = { id = raw.id, kind = raw.kind, title = raw.title, lessons = {} }
    local unit_keys = {}
    counters[raw.kind] = counters[raw.kind] or { lesson = 0, review = 0 }
    local counter = counters[raw.kind]

    for i, keys in ipairs(raw.lessons) do
      if #keys > 0 then
        vim.list_extend(allowed, keys)
        vim.list_extend(unit_keys, keys)
        counter.lesson = counter.lesson + 1

        add_lesson(unit, {
          id = raw.kind .. "-" .. counter.lesson,
          title = raw.lesson_titles and raw.lesson_titles[i] or keys_title(keys),
          new_keys = vim.deepcopy(keys),
          review = false,
          steps = M.steps.lesson,
        })
      end
    end

    if #unit.lessons > 0 then
      counter.review = counter.review + 1
      -- letters have several review lessons (one per row/set), the other units have one
      local review_id = raw.kind == "letters" and ("letters-review-" .. counter.review) or (raw.kind .. "-review")

      add_lesson(unit, {
        id = review_id,
        title = "Review: " .. unit.title,
        new_keys = {},
        review_keys = unit_keys,
        review = true,
        steps = M.steps.review,
      })

      if enabled[raw.kind] ~= false then
        table.insert(curriculum.units, unit)
      end
    end
  end

  for _, unit in ipairs(curriculum.units) do
    for _, lesson in ipairs(unit.lessons) do
      table.insert(curriculum.lessons, lesson)
      lesson.index = #curriculum.lessons
      curriculum.by_id[lesson.id] = lesson
    end
  end

  if #curriculum.lessons == 0 then
    error "typr: every lessons unit is disabled"
  end

  return curriculum
end

-- the lesson after `id`, or nil at the end of the curriculum
M.next = function(curriculum, id)
  local lesson = curriculum.by_id[id]
  return lesson and curriculum.lessons[lesson.index + 1] or nil
end

-- build from typr's config
M.from_config = function(config)
  return M.build {
    order = config.lessons.order,
    kblayout = config.kblayout,
    units = config.lessons.units,
  }
end

return M
