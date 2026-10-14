local explorer = require("ui.explorer")
local terminal = require("ui.terminal")

local M = {}

local function opens_other_buffer(selected, opts)
  local entry = selected[1] and require("fzf-lua.path").entry_to_file(selected[1], opts, opts._uri)
  return entry and entry.bufnr ~= vim.api.nvim_get_current_buf()
end

function M.setup()
  local actions = require("fzf-lua.actions")
  local open_entry = actions.vimcmd_entry
  actions.vimcmd_entry = function(command, selected, opts, ...)
    if opens_other_buffer(selected, opts) then
      terminal.uncover()
    end
    explorer.leave()
    return open_entry(command, selected, opts, ...)
  end
end

return M
