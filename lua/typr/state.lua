local M = {
  ns = vim.api.nvim_create_namespace "Typr",
  xpad = 2,
  w = 80,
  h = 20,
  linecount = 2,
  default_lines = {},
  ui_lines = {},
  lastchar = nil,
  words_row = 4,
  timer = vim.uv.new_timer(),
  secs = 0,
  months_toggled = false,
  tab = "  Dashboard",
  winlayout = "horizontal",
  horiz_i = 1,

  -- temporary!
  -- stats = {} -- data stored here after test finishes
  -- then saved to disk and this table is reset

  ----------------------- user config -----------------------
  config = {
    mode = "words", -- words, phrases
    winlayout = "responsive",
    kblayout = "qwerty",
    wpm_goal = 130,
    numbers = false,
    symbols = false,
    random = false,
    phrases = nil, -- can be a table of strings
    insert_on_start = false,
    stats_filepath = vim.fn.stdpath "data" .. "/typrstats",
    mappings = nil,
    -- or function(buf) end
    -- mappings = function(buf)
    --  vim.keymap.set("n", "a, anything, { buffer = buf })
    -- end,
    on_attach = nil,
    -- or function(buf) end
    -- on_attach = function(buf)
    --  vim.b[buf].minipairs_disable = true
    -- end,

    -- key by key lessons, see docs/key-by-key-lessons.md
    lessons = {
      order = "layout", -- "layout" | "frequency" | list of strings, each one lesson's new keys e.g { "fj", "dk" }
      units = { letters = true, capitals = true, punctuation = true, numbers = true, symbols = true },
      min_accuracy = 94,
      min_wpm = 15,
      -- thresholds for 2 and 3 stars, 1 star = passing
      stars = {
        { accuracy = 97, wpm = 25 },
        { accuracy = 99, wpm = 35 },
      },
      -- per unit overrides of min_accuracy / min_wpm
      thresholds = {
        symbols = { min_wpm = 10 },
      },
      lines = { drill = 1, combos = 2, words = 2, test = 3 },
      adaptive = true,
      lock = true, -- false = every lesson can be selected
      min_word_pool = 15,
      filepath = vim.fn.stdpath "data" .. "/typrlessons",
    },
  },

  -- for stats
  data = {},
}

M.reset_vars = function()
  M.lastchar = nil
  M.secs = 0

  M.stats = {
    accuracy = 0,
    wpm = 0,
    rawpm = 0,
    correct_word_ratio = "?",
    total_char_count = 0,
    typed_char_count = 0,
    char_times = {},
    char_stats = { all = 0, wrong = 0 },
    word_stats = { all = 0, wrong = 0 },
  }

  M.timer:stop()
end

M.reset_vars()

M.w_with_pad = M.w - (2 * M.xpad)

return M
