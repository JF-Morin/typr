local M = {}
local api = vim.api
local state = require "typr.state"
local layout = require "typr.ui.layout"
local volt = require "volt"
local utils = require "typr.utils"
local session = require "typr.session"

M.setup = function(opts)
  state.config = vim.tbl_deep_extend("force", state.config, opts or {})
  require("typr.stats.utils").restore_stats()
end

local lessons_mode = function()
  return state.config.mode == "lessons"
end

-- the session of the Typing tab, created once and reused each time the window opens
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

-- :Typr
M.open = function()
  require("typr.window").open()
end

-- create the Typing tab's buffer (state.h must be set: the content is centered in it)
M.create_typing_view = function()
  local s = M.typing_session()
  local buf = api.nvim_create_buf(false, true)
  s:set_buf(buf)

  s:gen_default_lines()
  s:initialize_volt(true)

  volt.run(buf, {
    custom_empty_lines = function()
      s:set_emptylines()
    end,
  })

  vim.bo[buf].filetype = "typr"
  vim.bo[buf].ma = true

  s:attach()
  require "typr.mappings"(s)

  api.nvim_buf_call(buf, function()
    pcall(function()
      require("cmp").setup.buffer { enabled = false }
    end)
  end)

  if type(state.config.on_attach) == "function" then
    state.config.on_attach(buf)
  end

  return buf
end

return M
