-- setup of the embedded nvim driven by tests/e2e.lua
local tmpdir = vim.env.TYPR_TEST_DIR
vim.o.columns, vim.o.lines = 120, 40
vim.cmd "runtime plugin/typr.lua"
require("typr").setup {
  stats_filepath = tmpdir .. "/typrstats",
  lessons = { filepath = tmpdir .. "/typrlessons" },
}

local api = vim.api
local state = require "typr.state"

-- helpers callable over rpc
_G.T = {
  state = state,
  lessons = require "typr.lessons",
}

-- typing sessions (lua/typr/session.lua): of the Typing tab, of the Lessons tab
T.s = function()
  return require("typr").typing_session()
end
T.ls = function()
  return require("typr.lessons").session()
end
local function sess(which)
  return which == "lessons" and T.ls() or T.s()
end

-- view shown in the window: typing, lessons_map, lessons_typing or stats
T.shown = function()
  for view, buf in pairs(state.views) do
    if api.nvim_win_get_buf(state.win) == buf then
      return view
    end
  end
end

-- floating windows open (the typr window + its dim backdrop)
T.floats = function()
  return #vim.tbl_filter(function(w)
    return api.nvim_win_get_config(w).relative ~= ""
  end, api.nvim_list_wins())
end

T.sizes = function(which)
  local buf = sess(which).buf
  return {
    win = api.nvim_win_get_height(state.win),
    h = state.h,
    volt = require("volt.state")[buf].h,
    buflines = api.nvim_buf_line_count(buf),
  }
end

-- lines of a layout section of a typing view, by section name
local function section(which, name)
  local s = sess(which)
  for _, sec in ipairs(s.layout) do
    if sec.name == name then
      return sec.lines(s.buf)
    end
  end
  error("no section " .. name)
end

T.section = function(which, name)
  return vim.inspect(section(which, name))
end

T.width = function(which, name)
  local w = 0
  for _, line in ipairs(section(which, name)) do
    local lw = 0
    for _, m in ipairs(line) do
      lw = lw + vim.fn.strwidth(m[1])
    end
    w = math.max(w, lw)
  end
  return w
end

-- extmarks: volt and typr use id = row + 1; anything else is a leftover from an older layout
T.stale_extmarks = function(buf)
  local bad = {}
  for _, m in ipairs(api.nvim_buf_get_extmarks(buf, state.ns, 0, -1, {})) do
    if m[1] ~= m[2] + 1 then
      table.insert(bad, m)
    end
  end
  return bad
end

-- lesson map rows (text) as drawn
T.map_rows = function()
  local out = {}
  local buf = state.views.lessons_map
  for _, m in ipairs(api.nvim_buf_get_extmarks(buf, state.ns, 0, -1, { details = true })) do
    local text, hls = {}, {}
    for _, chunk in ipairs(m[4].virt_text or {}) do
      table.insert(text, chunk[1])
      hls[chunk[2] or ""] = true
    end
    out[m[2] + 1] = { text = table.concat(text), selected = hls.Visual == true }
  end
  return out
end

vim.notify = function(msg)
  T.notified = msg
end

-- the window as plain text: visible buffer lines with the extmark virt text drawn over them
T.render = function()
  local buf = api.nvim_win_get_buf(state.win)
  local top = vim.fn.line("w0", state.win)
  local out = {}
  local lines = api.nvim_buf_get_lines(buf, top - 1, top - 1 + state.h, false)
  local marks = api.nvim_buf_get_extmarks(buf, state.ns, 0, -1, { details = true })
  for i, l in ipairs(lines) do
    local cells = vim.fn.split(l .. string.rep(" ", state.w), "\\zs")
    for _, m in ipairs(marks) do
      if m[2] == top + i - 2 and m[4].virt_text then
        local col = (m[4].virt_text_win_col or 0) + 1
        for _, chunk in ipairs(m[4].virt_text) do
          for _, ch in ipairs(vim.fn.split(chunk[1], "\\zs")) do
            cells[col] = ch
            col = col + vim.fn.strwidth(ch)
          end
        end
      end
    end
    out[i] = "│" .. table.concat(cells):gsub("%s+$", "")
  end
  return table.concat(out, "\n")
end
