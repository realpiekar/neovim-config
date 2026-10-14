local api = vim.api
local hunk_list = require("diff.hunks")
local unified_diff = require("diff.unified")
local M = {}

function M.label(current, count)
  if count == 0 then
    return ""
  elseif current > 0 then
    return ("%d/%d"):format(current, count)
  end
  return ("%d %s"):format(count, count == 1 and "change" or "changes")
end

local function current_group(panel, groups)
  local on_left = api.nvim_get_current_win() == panel.left_win
  local win, side = on_left and panel.left_win or panel.right_win, on_left and 1 or 3
  local lnum = api.nvim_win_get_cursor(win)[1]
  local last = api.nvim_buf_line_count(api.nvim_win_get_buf(win))
  local unified = unified_diff.view(panel.right_win)
  local current = 0
  for index, group in ipairs(groups) do
    local above = unified and group[4] == 0 and 1 or 0
    if math.min(hunk_list.first_line(group, side) - above, last) <= lnum then
      current = index
    end
  end
  return current
end

function M.update(panel, hunks)
  local win, groups = panel.right_win, hunk_list.merge(hunks)
  local label = M.label(current_group(panel, groups), #groups)
  if vim.w[win].review_position ~= label then
    vim.w[win].review_position = label
    api.nvim__redraw({ win = win, winbar = true })
  end
end

return M
