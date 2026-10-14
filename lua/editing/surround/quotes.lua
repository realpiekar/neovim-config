local api, fn = vim.api, vim.fn
local delimiters = require("editing.delimiters")
local innermost = require("editing.surround.innermost")
local literal = require("editing.literal")
local range = require("editing.range")
local M = {}

local longest_paragraph = 100

local function quotes_of_string(node, quote)
  local row, col, end_row, end_col = node:range()
  local lines = api.nvim_buf_get_text(0, row, col, end_row, end_col, {})
  local prefix, rest = lines[1]:match("^([%w#]*)(.*)$")
  local size = vim.startswith(rest, quote:rep(3)) and 3 or 1
  local is_quoted = vim.startswith(rest, quote) and vim.endswith(lines[#lines], quote:rep(size))
  if is_quoted and #table.concat(lines) >= 2 * size then
    local open_col = col + #prefix
    return {
      open = range.on_row(row, open_col, open_col + size),
      close = range.on_row(end_row, end_col - size, end_col),
    }
  end
end

local function quotes_of_literal(cursor, quote)
  return vim.iter(literal.strings_around(cursor.row, cursor.col)):map(function(node)
    return quotes_of_string(node, quote)
  end):next()
end

local function inner_characters(opening, closing)
  return {
    open = range.on_row(opening.row, opening.end_col - 1, opening.end_col),
    close = range.on_row(closing.row, closing.col, closing.col + 1),
  }
end

local function pairs_around(cursor, char, first_row, last_row)
  local waiting, found = {}, {}
  for index, text in ipairs(api.nvim_buf_get_lines(0, first_row, last_row + 1, false)) do
    for _, mark in ipairs(delimiters.find(text, char)) do
      mark.row = first_row + index - 1
      local opening = waiting[#waiting]
      if not opening or opening.end_col - opening.col ~= mark.end_col - mark.col then
        table.insert(waiting, mark)
      else
        table.remove(waiting)
        local mark_end = { row = mark.row, col = mark.end_col - 1 }
        if not range.is_after(opening, cursor) and not range.is_after(cursor, mark_end) then
          table.insert(found, inner_characters(opening, mark))
        end
      end
    end
  end
  return innermost(found)
end

local function is_blank(row)
  return not fn.getline(row + 1):find("%S")
end

local function paragraph(row)
  local first_row, last_row = row, row
  while first_row > 0 and row - first_row < longest_paragraph and not is_blank(first_row - 1) do
    first_row = first_row - 1
  end
  while last_row + 1 < fn.line("$") and last_row - row < longest_paragraph and not is_blank(last_row + 1) do
    last_row = last_row + 1
  end
  return first_row, last_row
end

local function find_one(cursor, char)
  local found = quotes_of_literal(cursor, char) or pairs_around(cursor, char, cursor.row, cursor.row)
  if found or literal.has_parser() then
    return found
  end
  return pairs_around(cursor, char, paragraph(cursor.row))
end

function M.find(chars)
  local line, col = unpack(api.nvim_win_get_cursor(0))
  local found = {}
  for _, char in ipairs(chars) do
    found[#found + 1] = find_one({ row = line - 1, col = col }, char)
  end
  return innermost(found)
end

return M
