local split_diff = require("diff.split")
local unified_diff = require("diff.unified")
local missing_mode = require("git.objects").missing_mode
local M = {}

function M.split_view(panel)
  local view = split_diff.view(panel.tab)
  return view and view.wins[1] == panel.left_win and view.wins[2] == panel.right_win and view or nil
end

function M.hunks(panel)
  return (unified_diff.view(panel.right_win) or M.split_view(panel) or { hunks = {} }).hunks
end

function M.right_side(entry)
  return entry.mode == missing_mode and "base" or "target"
end

return M
