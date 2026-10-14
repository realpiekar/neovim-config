local api = vim.api
local diff_window = require("diff.window")
local registry = require("diff.registry")
local shown = require("diff.review.shown")
local split_diff = require("diff.split")
local M = {}

local function add_place(panel, win)
  local place = { buf = api.nvim_win_get_buf(win), ns = api.nvim_create_namespace("review_moved_" .. win) }
  api.nvim__ns_set(place.ns, { wins = { win } })
  table.insert(panel.review.marks, place)
  return place
end

local function with_blank_lines(buf, hunks, side, last)
  local at = side == "base" and 1 or 3
  for _, hunk in ipairs(hunks) do
    local stop = hunk[at] + hunk[at + 1] - 1
    if last >= hunk[at] and last < stop then
      local extended = last
      for _, line in ipairs(api.nvim_buf_get_lines(buf, last, stop, false)) do
        if line:find("%S") then
          return last
        end
        extended = extended + 1
      end
      return extended
    end
  end
  return last
end

local function mark_block(place, block, side, last, in_split)
  local buf, ns, first = place.buf, place.ns, block[side].lnum
  diff_window.mark_lines(buf, ns, first, last - first + 1, {
    hl_group = "ReviewMoved", hl_eol = true, priority = 1002, strict = false,
  })
  if in_split and side == "target" then
    diff_window.mark_lines(buf, ns, first, last - first + 1, {
      number_hl_group = "ReviewMovedNumber", priority = 1002,
    })
  end
  for _, span in ipairs(block.words[side == "base" and "old" or "new"]) do
    api.nvim_buf_set_extmark(buf, ns, span.lnum - 1, span.from, {
      end_col = span.to, hl_group = split_diff.word_groups[span.kind], priority = 1003, strict = false,
    })
  end
  api.nvim_buf_set_extmark(buf, ns, first - 1, 0, {
    virt_text = { { registry.moved_label(block, side), "ReviewMovedLabel" } },
    priority = 1002,
  })
end

local function mark_moved(panel, win, entry, side)
  local place = add_place(panel, win)
  local total, split = api.nvim_buf_line_count(place.buf), shown.split_view(panel)
  for _, block in ipairs(registry.blocks_in(panel, side, registry.side_path(entry, side))) do
    local last = block[side].lnum + block[side].count - 1
    if last <= total then
      local extended = split and with_blank_lines(place.buf, shown.hunks(panel), side, last) or last
      mark_block(place, block, side, extended, split ~= nil)
    end
  end
  api.nvim__redraw({ win = win, valid = false, flush = false })
end

local function mark_deleted(panel, win)
  local place = add_place(panel, win)
  diff_window.mark_lines(place.buf, place.ns, 1, api.nvim_buf_line_count(place.buf), {
    hl_group = "ReviewMinusEmph", hl_eol = true, priority = 1001,
  })
end

function M.clear(panel)
  for _, place in ipairs(panel.review.marks) do
    if api.nvim_buf_is_valid(place.buf) then
      api.nvim_buf_clear_namespace(place.buf, place.ns, 0, -1)
    end
  end
  panel.review.marks = {}
end

function M.paint(panel)
  M.clear(panel)
  local entry, win = panel.entries[panel.current_file], panel.right_win
  if not entry or not diff_window.valid(win) or api.nvim_win_get_buf(win) ~= panel.shown.buf then
    return
  end
  local side = shown.right_side(entry)
  if side == "base" then
    mark_deleted(panel, win)
  end
  mark_moved(panel, win, entry, side)
  if diff_window.valid(panel.left_win) then
    mark_moved(panel, panel.left_win, entry, "base")
  end
end

return M
