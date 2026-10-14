local fn = vim.fn
local range = require("editing.range")
local M = {}

local function place_of(position)
  local _, line, column = unpack(position)
  return { line = line, column = column }
end

local function whole_lines(first, last)
  first, last = fn.nextnonblank(first), fn.prevnonblank(last)
  if first == 0 or last < first then
    return {}
  end
  local indent, text = fn.getline(first):match("^%s*"), fn.getline(last):match("^.*%S")
  return { { row = first - 1, col = #indent, end_row = last - 1, end_col = #text } }
end

local function block_rows(first, last)
  local parts = {}
  for _, ends in ipairs(fn.getregionpos(first, last, { type = "\22" })) do
    local start, stop = place_of(ends[1]), place_of(ends[2])
    if start.column > 0 and stop.column > 0 then
      table.insert(parts, range.between(start, stop))
    end
  end
  return parts
end

function M.of_operator(motion_type)
  local first, last = fn.getpos("'["), fn.getpos("']")
  local start, stop = place_of(first), place_of(last)
  if motion_type == "line" then
    return whole_lines(start.line, stop.line)
  elseif motion_type == "block" then
    return block_rows(first, last)
  end
  local part = range.between(start, stop)
  return range.is_empty(part) and {} or { part }
end

function M.without_trailing_space(part)
  local first_col = part.end_row == part.row and part.col or 0
  local last_text = fn.getline(part.end_row + 1):sub(first_col + 1, part.end_col)
  local space = last_text:match("%S(%s+)$") or ""
  return vim.tbl_extend("force", part, { end_col = part.end_col - #space })
end

return M
