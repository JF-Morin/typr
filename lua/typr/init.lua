local M = {}
local api = vim.api
local state = require "typr.state"
local layout = require "typr.ui.layout"
local volt = require "volt"
local utils = require "typr.utils"
local voltstate = require "volt.state"
local session = require "typr.session"

M.setup = function(opts)
  state.config = vim.tbl_deep_extend("force", state.config, opts or {})
  require("typr.stats.utils").restore_stats()
end

local lessons_mode = function()
  return state.config.mode == "lessons"
end

-- the session of the typing window, created once and reused each time the window opens
M.typing_session = function()
  if not state.sessions.typing then
    state.sessions.typing = session.new {
      name = "typing",
      layout = layout,
      gen_lines = function(s)
        return utils.mode_funcs[state.config.mode](s)
      end,
      -- lessons save only per key stats, and must update before the results are drawn
      on_finish = function(s)
        if lessons_mode() then
          require("typr.lessons").on_step_finish(s)
        end
      end,
      after_finish = function(s)
        if not lessons_mode() then
          require("typr.stats.utils").save(s.stats, s.secs)
        end
      end,
    }
  end
  return state.sessions.typing
end

M.initialize_volt = function()
  M.typing_session():initialize_volt()
end

M.open = function()
  local s = M.typing_session()
  if s.buf then
    return
  end

  require "typr.ui.hl"(0)

  local buf = api.nvim_create_buf(false, true)
  s:set_buf(buf)

  local dim_buf = api.nvim_create_buf(false, true)
  local dim_win = api.nvim_open_win(dim_buf, false, {
    focusable = false,
    row = 0,
    col = 0,
    width = vim.o.columns,
    height = vim.o.lines - 2,
    relative = "editor",
    style = "minimal",
    border = "none",
  })

  vim.wo[dim_win].winblend = 20

  s:gen_default_lines()
  s:initialize_volt()

  state.h = voltstate[buf].h

  state.win = api.nvim_open_win(buf, true, {
    row = (vim.o.lines / 2) - (state.h / 2),
    col = (vim.o.columns / 2) - (state.w / 2),
    width = state.w,
    height = state.h,
    relative = "editor",
    style = "minimal",
    border = "single",
    zindex = 100,
  })

  api.nvim_win_set_hl_ns(state.win, state.ns)

  api.nvim_set_hl(state.ns, "FloatBorder", { link = "typrborder" })
  api.nvim_set_hl(state.ns, "Normal", { link = "typrnormal" })

  api.nvim_set_current_win(state.win)

  volt.run(buf, {
    h = 10,
    w = state.w_with_pad,
    custom_empty_lines = function()
      s:set_emptylines()
    end,
  })

  if state.config.insert_on_start then
    vim.api.nvim_command "startinsert"
  end

  ----------------- keymaps --------------------------
  volt.mappings {
    bufs = { buf, dim_buf },
    winclosed_event = true,
    after_close = function()
      s:detach()
      require("typr.lessons").on_close()
    end,
  }

  vim.bo[buf].filetype = "typr"
  vim.bo[buf].ma = true
  vim.wo[state.win].wrap = true
  vim.wo[state.win].sidescrolloff = 0
  vim.wo[state.win].virtualedit = "all"

  api.nvim_win_set_cursor(state.win, { s.words_row + 1, state.xpad })

  s:attach()

  require "typr.mappings"(s)

  pcall(function()
    require("cmp").setup.buffer { enabled = false }
  end)

  if type(state.config.on_attach) == "function" then
    state.config.on_attach(buf)
  end
end

return M
