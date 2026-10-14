local definitions = require("navigation.definitions")
local list = require("navigation.usages.list")
local targets = require("navigation.usages.target")

local M = {}

function M.list(origin, found)
  local target = targets.of(origin, found)
  list.open(target, target.is_local and targets.local_usages(origin, target) or nil)
end

function M.at_cursor()
  local origin, found = definitions.at_cursor()
  if origin then
    M.list(origin, found)
  else
    vim.notify("There is no name of a project file under the cursor", vim.log.levels.WARN)
  end
end

return M
