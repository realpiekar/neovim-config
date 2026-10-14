local fn = vim.fn
local indent = require("editing.indent")
local selection = require("editing.selection")
local M = {}

local last_move = {}

local function continues_last_move()
  return last_move.buf == vim.api.nvim_get_current_buf() and last_move.change == fn.changenr()
    and last_move.anchor == fn.line("v") and last_move.cursor == fn.line(".")
end

local function remember_move(block)
  last_move = {
    buf = vim.api.nvim_get_current_buf(), change = fn.changenr(), anchor = fn.line("v"), cursor = fn.line("."),
    block = block,
  }
end

local function current_block()
  if continues_last_move() then
    return last_move.block
  end
  local first, last = selection.lines_with_folds()
  return { first = first, last = last, indent_width = indent.used_width() }
end

local function count_lines_to_cross(block, direction, steps)
  local edge = direction > 0 and block.last or block.first
  local limit = direction > 0 and fn.line("$") or 1
  local target = edge
  for _ = 1, steps do
    if target == limit then
      break
    end
    target = target + direction
    local fold_edge = direction > 0 and fn.foldclosedend(target) or fn.foldclosed(target)
    target = fold_edge > 0 and fold_edge or target
  end
  return target - edge
end

local function close_undo_step()
  vim.go.undolevels = vim.go.undolevels
end

local function has_closed_fold(block)
  return vim.iter(fn.range(block.first, block.last)):any(function(line)
    return fn.foldclosed(line) > 0
  end)
end

local function put_lines(first, last, below)
  vim.cmd.move({ range = { first, last }, args = { below }, mods = { silent = true } })
end

local function swap_with_neighbours(block, shift)
  local first, last = block.first, block.last
  if has_closed_fold(block) and shift > 0 then
    put_lines(last + 1, last + shift, first - 1)
  elseif has_closed_fold(block) then
    put_lines(first + shift, first - 1, last)
  elseif shift > 0 then
    put_lines(first, last, last + shift)
  else
    put_lines(first, last, first + shift - 1)
  end
end

local function rule_matches_around(block, shift)
  local first_text = fn.nextnonblank(block.first)
  if first_text == 0 or first_text > block.last then
    return false
  end
  local line_after = fn.nextnonblank(shift > 0 and block.last + shift + 1 or block.first + shift)
  return indent.rule_matches(line_after > 0 and { first_text, line_after } or { first_text }, block.indent_width)
end

local function move_block(block, shift)
  local reindents = rule_matches_around(block, shift)
  if not (continues_last_move() and pcall(vim.cmd.undojoin)) then
    close_undo_step()
  end
  swap_with_neighbours(block, shift)
  local moved = { first = block.first + shift, last = block.last + shift, indent_width = block.indent_width }
  if reindents then
    indent.shift_by_rule(moved.first, moved.last, moved.indent_width)
  end
  close_undo_step()
  return moved
end

local function indent_size(line)
  return #fn.getline(line):match("^%s*")
end

local function on_same_character(place, indent_before, shift)
  local line = place.line + shift
  local indent_now = indent_size(line)
  local is_in_text = place.column > indent_before
  local column = is_in_text and place.column + indent_now - indent_before or math.min(place.column, indent_now + 1)
  return vim.tbl_extend("force", place, { line = line, column = column })
end

local function move(direction)
  if selection.reject_locked_buffer() then
    return
  end
  local steps = fn.mode() == "i" and 1 or vim.v.count1
  local block = current_block()
  local shift = count_lines_to_cross(block, direction, steps)
  if shift == 0 then
    return
  end
  local anchor, cursor = selection.ends()
  local anchor_indent, cursor_indent = indent_size(anchor.line), indent_size(cursor.line)
  local moved = move_block(block, shift)
  selection.set_ends(on_same_character(anchor, anchor_indent, shift), on_same_character(cursor, cursor_indent, shift))
  remember_move(moved)
end

function M.setup()
  vim.keymap.set({ "n", "x", "i" }, "<M-S-Up>", function()
    move(-1)
  end, { desc = "Move Lines Up" })
  vim.keymap.set({ "n", "x", "i" }, "<M-S-Down>", function()
    move(1)
  end, { desc = "Move Lines Down" })
end

return M
