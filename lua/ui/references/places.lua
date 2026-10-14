local api = vim.api
local big_files = require("big_files")
local inserting = require("diff.window").inserting
local revision_buffer = require("diff.revision_buffer")
local occurrences = require("occurrences")
local text = require("ui.references.text")
local M = {}

local most_lines = 2000
local prose = { [""] = true, gitcommit = true, markdown = true, text = true }

function M.holds_code(buf)
  local is_file = vim.bo[buf].buftype == "" or revision_buffer.parse(api.nvim_buf_get_name(buf)) ~= nil
  local is_code = is_file and not prose[vim.bo[buf].filetype] and not big_files.is_big(buf)
  return is_code and api.nvim_buf_line_count(buf) <= most_lines
end

function M.cursor()
  local row, column = unpack(api.nvim_win_get_cursor(0))
  if inserting() then
    column = text.word_column(api.nvim_get_current_line(), column)
  end
  return row - 1, column
end

function M.at_cursor()
  local buf = api.nvim_get_current_buf()
  if not M.holds_code(buf) then
    return {}
  end
  local row, column = M.cursor()
  local found = occurrences.find(buf, row, column) or text.find(buf, row, column)
  for index, place in ipairs(found) do
    if place.row == row and place.column <= column and column < place.end_column then
      return found, index
    end
  end
  return {}
end

return M
