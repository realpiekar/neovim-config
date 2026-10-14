local api = vim.api
local M = {}

local function replace_range(range, text)
  api.nvim_buf_set_text(0, range.row, range.col, range.end_row, range.end_col, { text })
end

function M.wrap(part, text)
  api.nvim_buf_set_text(0, part.end_row, part.end_col, part.end_row, part.end_col, { text.close })
  api.nvim_buf_set_text(0, part.row, part.col, part.row, part.col, { text.open })
end

local function position_after(cursor, range, text)
  local row, col = cursor.row, cursor.col
  if row < range.row or row == range.row and col < range.col then
    return cursor
  elseif row < range.end_row or row == range.end_row and col < range.end_col then
    return { row = range.row, col = range.col }
  elseif row > range.end_row then
    return { row = row - (range.end_row - range.row), col = col }
  end
  return { row = range.row, col = range.col + #text + col - range.end_col }
end

function M.replace(pair, text)
  local line, col = unpack(api.nvim_win_get_cursor(0))
  local cursor = { row = line - 1, col = col }
  replace_range(pair.close, text.close)
  cursor = position_after(cursor, pair.close, text.close)
  replace_range(pair.open, text.open)
  cursor = position_after(cursor, pair.open, text.open)
  api.nvim_win_set_cursor(0, { cursor.row + 1, cursor.col })
end

return M
