local state = require "typr.state"
local map = vim.keymap.set
local api = vim.api
local myapi = require "typr.api"

-- s: the typing session of the window (lua/typr/session.lua)
return function(s)
  map("n", "i", function()
    api.nvim_win_set_cursor(state.win, { s.words_row + 1, state.xpad })
    vim.cmd.startinsert()
  end, { buffer = s.buf })

  map("n", "<C-r>", function()
    api.nvim_win_set_cursor(state.win, { s.words_row + 1, state.xpad })
    myapi.restart()
  end, { buffer = s.buf })

  map("n", "s", myapi.toggle_symbols, { buffer = s.buf })
  map("n", "n", myapi.toggle_numbers, { buffer = s.buf })
  map("n", "r", myapi.toggle_random, { buffer = s.buf })
  map("n", "p", myapi.toggle_phrases, { buffer = s.buf })
  map("n", "l", myapi.toggle_lessons, { buffer = s.buf })
  map("n", "L", function()
    if state.config.mode == "lessons" then
      require("typr.lessons.ui").pick()
    end
  end, { buffer = s.buf })

  -- lessons: continue to the next step / lesson; default <CR> otherwise
  map("n", "<CR>", function()
    if state.config.mode ~= "lessons" then
      return "<CR>"
    end
    vim.schedule(require("typr.lessons").continue)
    return ""
  end, { buffer = s.buf, expr = true })

  for _, v in ipairs { 3, 6, 9 } do
    map("n", tostring(v), function()
      myapi.set_linecount(v)
    end, { buffer = s.buf })
  end

  map("n", "o", "", { buffer = s.buf })
  map("i", "<cr>", "", { buffer = s.buf })

  if state.config.mappings then
    state.config.mappings(s.buf)
  end
end
