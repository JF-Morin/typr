local M = {}
local state = require "typr.state"
local layout = require "typr.ui.layout"
local utils = require "typr.utils"
local session = require "typr.session"

M.setup = function(opts)
  state.config = vim.tbl_deep_extend("force", state.config, opts or {})
  require("typr.stats.utils").restore_stats()
end

-- the session of the Typing tab (free practice: words / phrases), created once and reused
-- each time the window opens
M.typing_session = function()
  if not state.sessions.typing then
    state.sessions.typing = session.new {
      name = "typing",
      layout = layout,
      gen_lines = function(s)
        local gen = utils.mode_funcs[state.config.mode] or utils.mode_funcs.words
        return gen(s)
      end,
      after_finish = function(s)
        require("typr.stats.utils").save(s.stats, s.secs)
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

-- create the Typing tab's buffer
M.create_typing_view = function()
  local s = M.typing_session()
  local buf = s:create_view()
  require "typr.mappings"(s)
  s:user_hooks()
  return buf
end

return M
