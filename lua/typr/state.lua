local M = {
  ns = vim.api.nvim_create_namespace "Typr",
  xpad = 2,
  w = 80,
  h = 20, -- text rows of the window (its height without the tab bar)

  -- the window (lua/typr/window.lua)
  win = nil,
  tab = nil, -- "typing" | "lessons" | "stats": tab shown
  last_tab = nil, -- for config.default_tab = "last"
  views = {}, -- view -> buffer: typing, lessons_map, lessons_typing, stats
  lessons_view = "map", -- view of the Lessons tab: "map" | "typing"
  -- typing sessions (lua/typr/session.lua): the test state of each typing view
  sessions = {},

  -- stats tab: sub-tab shown, activity months toggle
  stats_view = { tab = "  Dashboard", months_toggled = false },

  ----------------------- user config -----------------------
  config = {
    mode = "words", -- Typing tab: words, phrases
    default_tab = "last", -- tab :Typr opens on: "last" (last used, typing at first) | "typing" | "lessons" | "stats"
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

M.w_with_pad = M.w - (2 * M.xpad)

return M
