local background_nvim = require("background_nvim")
local M = {}

function M.setup()
  local utils = require("fzf-lua.utils")
  local open_terminal = utils.termopen
  utils.termopen = function(command, options)
    options.env = vim.tbl_extend("force", options.env or {}, background_nvim.environment())
    return open_terminal(command, options)
  end
end

return M
