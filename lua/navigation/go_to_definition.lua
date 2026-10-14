local definitions = require("navigation.definitions")
local opening = require("navigation.opening")
local symbols = require("symbols")
local usages = require("navigation.usages")

local M = {}

function M.go()
  local origin, found = definitions.at_cursor()
  if not origin then
    vim.cmd("silent! normal! gd")
  elseif not found.best[1] then
    vim.notify(definitions.explain_absence(origin, found), vim.log.levels.WARN)
  elseif definitions.is_at(origin, found.best[1]) then
    usages.list(origin, found)
  elseif found.best[2] then
    symbols.choose(found.all, {
      root = origin.root,
      title = ("%d Definitions of %s"):format(#found.all, found.name),
      actions = opening.list_actions(),
    })
  else
    opening.open(origin, found.best[1])
  end
end

return M
