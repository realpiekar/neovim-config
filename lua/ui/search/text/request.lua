local changed = require("ui.search.text.worker.changed")
local query = require("ui.search.text.query")

local M = {}

function M.options(request, text, rules_folder)
  local options = vim.tbl_extend("force", {
    cwd = request.cwd, scope = request.scope, rules_folder = rules_folder,
  }, request.switches)
  options.query, options.filter = query.split(text)
  options.word = options.word and options.query ~= ""
  if options.scope.changed then
    options.scope = { only = changed.files(request.cwd, request.changed_list), ignored = true }
  end
  return options
end

return M
