local api = vim.api
local registry = require("diff.registry")
local shown = require("diff.review.shown")
local unified_diff = require("diff.unified")
local valid = require("diff.window").valid
local M = {}

local function place_cursor(win, lnum)
  api.nvim_set_current_win(win)
  vim.cmd("normal! m'")
  api.nvim_win_set_cursor(win, { math.max(1, math.min(lnum, api.nvim_buf_line_count(0))), 0 })
  vim.cmd("normal! zv^zz")
end

local function show_removed_at_top(win, group, lnum)
  local above = group[1] + group[2] - lnum
  local room = math.floor(api.nvim_win_get_height(win) / 2)
  vim.fn.winrestview({ topline = 1, topfill = math.min(group[2], above + room) })
end

local function land_on_removed(win, lnum)
  for _, group in ipairs(unified_diff.view(win).groups) do
    if lnum >= group[1] and lnum < group[1] + group[2] then
      place_cursor(win, group[3])
      if group[3] == 0 then
        show_removed_at_top(win, group, lnum)
      end
      return
    end
  end
end

local function land(panel, side, lnum)
  if side == shown.right_side(panel.entries[panel.current_file]) then
    place_cursor(panel.right_win, lnum)
  elseif valid(panel.left_win) then
    place_cursor(panel.left_win, lnum)
  else
    land_on_removed(panel.right_win, lnum)
  end
end

local function removed_block_at(panel, entry, win, lnum)
  local view, path = unified_diff.view(win), registry.side_path(entry, "base")
  for _, group in ipairs(view and view.groups or {}) do
    local first = math.max(group[3], 1)
    if lnum >= first and lnum < first + math.max(group[4], 1) then
      for line = group[1], group[1] + group[2] - 1 do
        local block = registry.block_at(panel, "base", path, line)
        if block then
          return block
        end
      end
    end
  end
end

local function other_side(side)
  return side == "base" and "target" or "base"
end

function M.paired_line(block, side, lnum)
  local own = side == "base" and 1 or 2
  local paired = block[other_side(side)].lnum
  for _, pair in ipairs(block.pairs) do
    if pair[own] <= lnum then
      paired = pair[3 - own]
    end
  end
  return paired
end

local function go_to_line(panel, side, path, lnum)
  if registry.side_path(panel.entries[panel.current_file], side) == path then
    return land(panel, side, lnum)
  end
  for index, candidate in ipairs(panel.entries) do
    if registry.side_path(candidate, side) == path then
      return panel:go_to(index, function()
        land(panel, side, lnum)
      end)
    end
  end
end

function M.to_other_end()
  local panel, win = registry.current_panel(), api.nvim_get_current_win()
  local entry = panel and panel.entries[panel.current_file]
  if not entry or (win ~= panel.right_win and win ~= panel.left_win) then
    return false
  end
  local lnum = api.nvim_win_get_cursor(win)[1]
  local side = win == panel.left_win and "base" or shown.right_side(entry)
  local block = registry.block_at(panel, side, registry.side_path(entry, side), lnum)
  if not block then
    block = removed_block_at(panel, entry, win, lnum)
    if not block then
      vim.notify("No moved code here", vim.log.levels.WARN)
      return true
    end
    side, lnum = "base", block.base.lnum
  end
  local other = other_side(side)
  go_to_line(panel, other, block[other].path, M.paired_line(block, side, lnum))
  return true
end

return M
