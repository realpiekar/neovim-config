local fn = vim.fn
local M = {}

function M.on_row(row, col, end_col)
  return { row = row, col = col, end_row = row, end_col = end_col }
end

local function end_of_character(line, column)
  local text = fn.getline(line)
  local character = fn.strpart(text, column - 1, 1, true)
  return math.min(#text, column - 1 + #character)
end

function M.between(first, last)
  return {
    row = first.line - 1,
    col = first.column - 1,
    end_row = last.line - 1,
    end_col = end_of_character(last.line, last.column),
  }
end

function M.is_after(one, other)
  return one.row > other.row or one.row == other.row and one.col > other.col
end

function M.is_empty(range)
  return range.end_row < range.row or range.end_row == range.row and range.end_col <= range.col
end

return M
