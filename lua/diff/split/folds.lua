local api = vim.api
local diff_window = require("diff.window")
local M = {}

function M.unchanged_starts(groups, total)
  local starts, context = {}, diff_window.context
  local old, new = 1, 1
  for index = 1, #groups + 1 do
    local group = groups[index]
    if (group and group[1] - context - 1 or total) > old then
      starts[#starts + 1] = { old, new }
    end
    if group then
      old, new = group[1] + group[2] + context, group[3] + group[4] + context
    end
  end
  return starts
end

function M.fold_unchanged(view, had_changes)
  view.unchanged = M.unchanged_starts(view.groups, api.nvim_buf_line_count(view.sides[1].buf))
  view.folded = nil
  for side, win in ipairs(view.wins) do
    local own = side * 2 - 1
    diff_window.fold(win, vim.tbl_map(function(group)
      return { group[own], group[own] + group[own + 1] - 1 }
    end, view.groups))
    if had_changes and not view.groups[1] then
      vim.wo[win][0].foldlevel = 0
    end
  end
end

local function read_folds(view, side)
  return api.nvim_win_call(view.wins[side], function()
    local state = { enabled = vim.wo.foldenable, level = vim.wo.foldlevel }
    for index, start in ipairs(view.unchanged) do
      state[index] = vim.fn.foldclosed(start[side]) ~= -1
    end
    return state
  end)
end

local function apply_folds(view, side)
  local options = vim.wo[0][0]
  options.foldenable = view.folded.enabled
  if options.foldlevel ~= view.folded.level then
    options.foldlevel = view.folded.level
  end
  for index, start in ipairs(view.folded.enabled and view.unchanged or {}) do
    if (vim.fn.foldclosed(start[side]) ~= -1) ~= view.folded[index] then
      vim.cmd(("silent! %d%s"):format(start[side], view.folded[index] and "foldclose" or "foldopen"))
    end
  end
end

function M.match(view, side)
  local states = { read_folds(view, 1), read_folds(view, 2) }
  if vim.deep_equal(states[1], states[2]) then
    view.folded = states[1]
    return false
  end
  if vim.deep_equal(states[side], view.folded) then
    side = 3 - side
  end
  view.folded = states[side]
  api.nvim_win_call(view.wins[3 - side], function()
    apply_folds(view, 3 - side)
  end)
  return true
end

return M
