local api = vim.api
local first_line = require("diff.hunks").first_line
local registry = require("diff.registry")
local shown = require("diff.review.shown")
local strip = require("diff.review.strip")
local M = {}

local function all_moved_away(hunk, moved_away)
  for lnum = hunk[1], hunk[1] + hunk[2] - 1 do
    if not moved_away[lnum] then
      return false
    end
  end
  return true
end

local function change_group(hunk, side, moved_away)
  local removed = hunk[4] == 0
  if removed and all_moved_away(hunk, moved_away) then
    return nil
  elseif removed or side == "base" then
    return "ReviewBarDelete"
  end
  return all_moved_away(hunk, moved_away) and "ReviewBarAdd" or "ReviewBarChange"
end

function M.rows(file, height)
  local scale = height / math.max(file.total, height)
  local function row(lnum)
    return math.max(1, math.min(height, math.floor((lnum - 1) * scale) + 1))
  end
  local groups = {}
  for _, hunk in ipairs(file.hunks) do
    local group = change_group(hunk, file.side, file.moved_away)
    if group then
      local first = first_line(hunk, 3)
      for index = row(first), row(first + math.max(hunk[4], 1) - 1) do
        groups[index] = groups[index] and groups[index] ~= group and "ReviewBarChange" or group
      end
    end
  end
  for _, block in ipairs(file.moved_blocks) do
    local place = block[file.side]
    for index = row(place.lnum), row(place.lnum + place.count - 1) do
      groups[index] = "ReviewBarMoved"
    end
  end
  local scrollable = file.top > 1 or file.bottom < file.total
  local thumb_first, thumb_last = row(file.top), row(file.bottom)
  local rows = {}
  for index = 1, height do
    local in_thumb = scrollable and index >= thumb_first and index <= thumb_last
    rows[index] = { groups[index] or in_thumb and "ReviewBarThumb" or "" }
  end
  return rows
end

function M.update(panel, hunks)
  local win = panel.right_win
  local height = strip.height(win)
  if #hunks == 0 or height < 1 then
    return strip.close(panel, "bar")
  end
  local entry = panel.entries[panel.current_file]
  local side = entry and shown.right_side(entry)
  local moved_lines = registry.moved_lines(panel.tab)
  local rows = M.rows({
    hunks = hunks,
    side = side,
    moved_away = moved_lines and moved_lines.old or {},
    moved_blocks = entry and registry.blocks_in(panel, side, registry.side_path(entry, side)) or {},
    total = api.nvim_buf_line_count(api.nvim_win_get_buf(win)),
    top = vim.fn.line("w0", win),
    bottom = vim.fn.line("w$", win),
  }, height)
  strip.show(panel, "bar", api.nvim_win_get_width(win) - 1, rows, "ReviewBar")
end

return M
