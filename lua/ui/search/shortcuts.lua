local M = {}

local function without_address(row)
  return (row:gsub("function: ?0x%x+$", ""))
end

function M.setup()
  local core, providers = require("fzf-lua.core"), require("fzf-lua.providers.nvim")
  local open = providers.keymaps
  providers.keymaps = function(opts)
    local show = core.fzf_exec
    core.fzf_exec = function(rows, shown_opts)
      return show(vim.tbl_map(without_address, rows), shown_opts)
    end
    local results = vim.F.pack_len(pcall(open, opts))
    core.fzf_exec = show
    if not results[1] then
      error(results[2], 0)
    end
    return unpack(results, 2, results.n)
  end
end

return M
