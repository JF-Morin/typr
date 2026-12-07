-- setup of the embedded nvim driven by tests/e2e.lua
local tmpdir = vim.env.TYPR_TEST_DIR
vim.o.columns, vim.o.lines = 120, 40
vim.cmd "runtime plugin/typr.lua"
require("typr").setup {
  stats_filepath = tmpdir .. "/typrstats",
  lessons = { filepath = tmpdir .. "/typrlessons" },
}

-- helpers callable over rpc
_G.T = {
  state = require "typr.state",
  -- the typing window's session (lua/typr/session.lua): default_lines, linecount, words_row, buf...
  s = function()
    return require("typr").typing_session()
  end,
  lessons = require "typr.lessons",
  sizes = function()
    local state = require "typr.state"
    return {
      win = vim.api.nvim_win_get_height(state.win),
      h = state.h,
      volt = require("volt.state")[T.s().buf].h,
      buflines = vim.api.nvim_buf_line_count(T.s().buf),
    }
  end,
  -- floating windows open (the typr window + its dim backdrop)
  floats = function()
    return #vim.tbl_filter(function(w)
      return vim.api.nvim_win_get_config(w).relative ~= ""
    end, vim.api.nvim_list_wins())
  end,
  shown = function()
    local state = require "typr.state"
    for tab, buf in pairs(state.views) do
      if vim.api.nvim_win_get_buf(state.win) == buf then
        return tab
      end
    end
  end,
  ui = function(section)
    return vim.inspect(require("typr.ui")[section](T.s().buf))
  end,
}

-- extmarks: volt and typr use id = row + 1; anything else is a leftover from an older layout
T.stale_extmarks = function()
  local state = require "typr.state"
  local bad = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(T.s().buf, state.ns, 0, -1, {})) do
    if m[1] ~= m[2] + 1 then
      table.insert(bad, m)
    end
  end
  return bad
end

T.width = function(section)
  local w = 0
  for _, line in ipairs(require("typr.ui")[section](T.s().buf)) do
    local lw = 0
    for _, m in ipairs(line) do
      lw = lw + vim.fn.strwidth(m[1])
    end
    w = math.max(w, lw)
  end
  return w
end

-- picker: record the entries and pick T.choice
vim.ui.select = function(items, opts, cb)
  T.picked = vim.tbl_map(opts.format_item, items)
  cb(T.choice and items[T.choice] or nil)
end
vim.notify = function(msg)
  T.notified = msg
end

-- the typr window as plain text: buffer lines with the extmark virt text drawn over them
T.render = function()
  local state = require "typr.state"
  local out = {}
  local lines = vim.api.nvim_buf_get_lines(T.s().buf, 0, -1, false)
  local marks = vim.api.nvim_buf_get_extmarks(T.s().buf, state.ns, 0, -1, { details = true })
  for i, l in ipairs(lines) do
    local cells = vim.fn.split(l .. string.rep(" ", state.w), "\\zs")
    for _, m in ipairs(marks) do
      if m[2] == i - 1 and m[4].virt_text then
        local col = (m[4].virt_text_win_col or 0) + 1
        for _, chunk in ipairs(m[4].virt_text) do
          for _, ch in ipairs(vim.fn.split(chunk[1], "\\zs")) do
            cells[col] = ch
            col = col + vim.fn.strwidth(ch)
          end
        end
      end
    end
    out[i] = "│" .. table.concat(cells):sub(1, 400):gsub("%s+$", "")
  end
  return table.concat(out, "\n")
end
