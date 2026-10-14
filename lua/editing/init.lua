local duplicate = require("editing.duplicate")
local move = require("editing.move")
local pairs_while_typing = require("editing.pairs")
local surround = require("editing.surround")
local M = {}

function M.setup()
  move.setup()
  duplicate.setup()
  pairs_while_typing.setup()
  surround.setup()
end

return M
