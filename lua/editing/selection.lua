local fn = vim.fn
local M = {}

function M.reject_locked_buffer()
  if not vim.bo.modifiable then
    vim.notify("Buffer is not modifiable", vim.log.levels.WARN)
  end
  return not vim.bo.modifiable
end

function M.is_active()
  return fn.mode():find("^[vV\22]") ~= nil
end

function M.lines()
  local anchor, cursor = fn.line("v"), fn.line(".")
  return math.min(anchor, cursor), math.max(anchor, cursor)
end

function M.text()
  return fn.getregion(fn.getpos("v"), fn.getpos("."), { type = fn.mode() })
end

function M.contains(line, column)
  if not M.is_active() then
    return false
  end
  local pieces = fn.getregionpos(fn.getpos("v"), fn.getpos("."), { type = fn.mode(), eol = true })
  return vim.iter(pieces):any(function(piece)
    local first, last = piece[1], piece[2]
    return first[2] == line and column >= first[3] and column <= last[3]
  end)
end

function M.lines_with_folds()
  local first, last = M.lines()
  local fold_start, fold_end = fn.foldclosed(first), fn.foldclosedend(last)
  return fold_start > 0 and fold_start or first, fold_end > 0 and fold_end or last
end

function M.ends()
  local anchor, cursor = fn.getpos("v"), fn.getcurpos()
  local follows_line_end = cursor[5] == vim.v.maxcol
  return { line = anchor[2], column = anchor[3] },
    { line = cursor[2], column = cursor[3], follows_line_end = follows_line_end }
end

local function set_cursor(place)
  local position = { 0, place.line, place.column, 0 }
  if place.follows_line_end then
    table.insert(position, vim.v.maxcol)
  end
  fn.setpos(".", position)
end

function M.set_ends(anchor, cursor)
  if M.is_active() then
    set_cursor(anchor)
    vim.cmd("normal! o")
  end
  set_cursor(cursor)
end

return M
