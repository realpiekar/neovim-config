local api, fn = vim.api, vim.fn
local range = require("editing.range")
local M = {}

local function element_around_cursor()
  local view, first, last = fn.winsaveview(), fn.getpos("'<"), fn.getpos("'>")
  vim.cmd("noautocmd silent! normal! vat\27")
  local start, stop = api.nvim_buf_get_mark(0, "<"), api.nvim_buf_get_mark(0, ">")
  fn.setpos("'<", first)
  fn.setpos("'>", last)
  fn.winrestview(view)
  return { row = start[1] - 1, col = start[2] }, { row = stop[1] - 1, end_col = stop[2] + 1 }
end

function M.find()
  local start, stop = element_around_cursor()
  local lines = api.nvim_buf_get_text(0, start.row, start.col, stop.row, stop.end_col, {})
  local text = table.concat(lines, "\n")
  local opening, closing = text:match("^<[%w_][^>]*>"), text:match("</[^>]*>$")
  if not opening or not closing then
    return
  end
  local opening_lines = vim.split(opening, "\n")
  local open = range.on_row(start.row, start.col, start.col + #opening)
  if #opening_lines > 1 then
    open.end_row, open.end_col = start.row + #opening_lines - 1, #opening_lines[#opening_lines]
  end
  return { open = open, close = range.on_row(stop.row, stop.end_col - #closing, stop.end_col) }
end

function M.ask()
  local ok, answer = pcall(fn.input, { prompt = "Tag: " })
  local tag = ok and vim.trim(answer):gsub("^<", ""):gsub(">$", "") or ""
  local name = tag:match("^[%a_][%w_.:-]*")
  if name then
    return { open = "<" .. tag .. ">", close = "</" .. name .. ">" }
  elseif tag ~= "" then
    vim.notify("Not a tag name: " .. tag, vim.log.levels.WARN)
  end
end

return M
