local api, fn = vim.api, vim.fn
local comparison_tab = require("diff.comparison_tab")
local M = {}

local ns = api.nvim_create_namespace("references")
local mark_priority, match_priority = 199, 10
local overlays = {}

local function remove_overlay(win)
  for _, id in ipairs(overlays[win].matches) do
    pcall(fn.matchdelete, id, win)
  end
  overlays[win] = nil
end

local function marked_positions(buf)
  local positions = {}
  for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })) do
    local _, row, column, details = unpack(mark)
    if details.end_row == row and details.end_col > column then
      positions[details.hl_group] = positions[details.hl_group] or {}
      table.insert(positions[details.hl_group], { row + 1, column + 1, details.end_col - column })
    end
  end
  return positions
end

function M.overlay_diffs(buf)
  local positions = marked_positions(buf)
  for _, win in ipairs(fn.win_findbuf(buf)) do
    if overlays[win] then
      remove_overlay(win)
    end
    if next(positions) and comparison_tab.shows_diff(win) then
      overlays[win] = { buf = buf, matches = {} }
      for group, places in pairs(positions) do
        table.insert(overlays[win].matches, fn.matchaddpos(group, places, match_priority, -1, { window = win }))
      end
    end
  end
end

function M.remove_stale_overlays()
  for win, overlay in pairs(overlays) do
    if not api.nvim_win_is_valid(win) or api.nvim_win_get_buf(win) ~= overlay.buf then
      remove_overlay(win)
    end
  end
end

function M.clear(buf)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for win, overlay in pairs(overlays) do
    if overlay.buf == buf then
      remove_overlay(win)
    end
  end
end

function M.show(buf, places)
  M.clear(buf)
  for _, place in ipairs(places) do
    api.nvim_buf_set_extmark(buf, ns, place.row, place.column, {
      end_col = place.end_column, priority = mark_priority,
      hl_group = place.write and "LspReferenceWrite" or "LspReferenceText",
    })
  end
  M.overlay_diffs(buf)
end

function M.covers(buf, row, column)
  local here = { row, column }
  local marks = api.nvim_buf_get_extmarks(buf, ns, here, here, { details = true, overlap = true })
  return vim.iter(marks):any(function(mark)
    return mark[4].end_row > row or mark[4].end_col > column
  end)
end

return M
