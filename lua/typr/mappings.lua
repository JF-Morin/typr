local state = require "typr.state"
local map = vim.keymap.set
local api = vim.api
local myapi = require "typr.api"

-- keys of the Typing tab (i, o, insert <cr> and user hooks: Session:create_view / user_hooks)
-- s: its typing session (lua/typr/session.lua)
return function(s)
  map("n", "<C-r>", function()
    api.nvim_win_set_cursor(state.win, { s.words_row + 1, state.xpad })
    myapi.restart()
  end, { buffer = s.buf })

  map("n", "s", myapi.toggle_symbols, { buffer = s.buf })
  map("n", "n", myapi.toggle_numbers, { buffer = s.buf })
  map("n", "r", myapi.toggle_random, { buffer = s.buf })
  map("n", "p", myapi.toggle_phrases, { buffer = s.buf })

  for _, v in ipairs { 3, 6, 9 } do
    map("n", tostring(v), function()
      myapi.set_linecount(v)
    end, { buffer = s.buf })
  end
end
