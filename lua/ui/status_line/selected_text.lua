local api, fn = vim.api, vim.fn
local selection = require("editing.selection")
local words = require("text")
local M = {}

local most_counted_bytes = 512 * 1024
local without_composing_characters = true

local function byte_position(buf, place)
  return api.nvim_buf_get_offset(buf, place.line - 1) + place.column
end

local function count_bytes(buf, first, last)
  if fn.mode() == "v" then
    local anchor, cursor = selection.ends()
    return math.abs(byte_position(buf, cursor) - byte_position(buf, anchor))
  end
  return api.nvim_buf_get_offset(buf, last) - api.nvim_buf_get_offset(buf, first - 1)
end

local function count_characters(first, last)
  local mode = fn.mode()
  local lines = mode == "V" and api.nvim_buf_get_lines(0, first - 1, last, false) or selection.text()
  local line_breaks = ({ V = #lines, v = #lines - 1 })[mode] or 0
  return fn.strchars(table.concat(lines), without_composing_characters) + line_breaks
end

function M.size(buf)
  if not selection.is_active() then
    return
  end
  local first, last = selection.lines()
  local lines = words.plural(last - first + 1, "line")
  if count_bytes(buf, first, last) > most_counted_bytes then
    return lines
  end
  local characters = words.plural(count_characters(first, last), "char")
  local is_part_of_one_line = first == last and fn.mode() ~= "V"
  return is_part_of_one_line and characters or lines .. ", " .. characters
end

return M
