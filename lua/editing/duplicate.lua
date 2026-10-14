local api, fn = vim.api, vim.fn
local range = require("editing.range")
local selection = require("editing.selection")
local M = {}

local function moved_down(place, count)
  return vim.tbl_extend("force", place, { line = place.line + count })
end

local function duplicate_lines(count)
  local first, last = selection.lines_with_folds()
  local anchor, cursor = selection.ends()
  local lines, copies = api.nvim_buf_get_lines(0, first - 1, last, false), {}
  for _ = 1, count do
    vim.list_extend(copies, lines)
  end
  api.nvim_buf_set_lines(0, last, last, false, copies)
  selection.set_ends(moved_down(anchor, #copies), moved_down(cursor, #copies))
end

local function is_in_order(one, other)
  return one.line < other.line or one.line == other.line and one.column <= other.column
end

local function insert_behind(stop, text)
  api.nvim_buf_set_text(0, stop.row, stop.col, stop.row, stop.col, text)
  local row, last_text = stop.row + #text - 1, text[#text]
  return { row = row, col = row == stop.row and stop.col + #last_text or #last_text }
end

local function duplicate_text(count)
  local anchor, cursor = selection.ends()
  local is_forward = is_in_order(anchor, cursor)
  local first, last = is_forward and anchor or cursor, is_forward and cursor or anchor
  local source = range.between(first, last)
  local text = api.nvim_buf_get_text(0, source.row, source.col, source.end_row, source.end_col, {})
  local ends_with_newline = last.column > #fn.getline(last.line)
  local last_character_size = source.end_col - (last.column - 1)
  local start, stop = nil, { row = source.end_row, col = source.end_col }
  for _ = 1, count do
    start = ends_with_newline and insert_behind(stop, { "", "" }) or stop
    stop = insert_behind(start, text)
  end
  local copy_first = { line = start.row + 1, column = start.col + 1 }
  local copy_last = { line = stop.row + 1, column = stop.col - last_character_size + 1 }
  selection.set_ends(is_forward and copy_first or copy_last, is_forward and copy_last or copy_first)
end

local function duplicate()
  if selection.reject_locked_buffer() then
    return
  end
  local mode, count = fn.mode(), vim.v.count1
  if mode == "\22" then
    vim.notify("A block selection cannot be duplicated", vim.log.levels.WARN)
  elseif mode == "v" then
    duplicate_text(count)
  else
    duplicate_lines(count)
  end
end

function M.setup()
  vim.keymap.set({ "n", "x" }, "<leader>cd", duplicate, { desc = "Duplicate" })
end

return M
