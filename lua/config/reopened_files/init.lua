local last_places = require("config.reopened_files.last_places")
local undo_history = require("config.reopened_files.undo_history")
local M = {}

function M.setup()
  undo_history.setup()
  last_places.setup()
end

return M
