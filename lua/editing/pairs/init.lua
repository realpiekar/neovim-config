local api, fn = vim.api, vim.fn
local big_files = require("big_files")
local brackets = require("editing.pairs.brackets")
local delimiters = require("editing.delimiters")
local indent = require("editing.indent")
local repeated_text = require("editing.pairs.repeated_text")
local strings = require("editing.pairs.strings")
local M = {}

local left, right = "<C-g>U<Left>", "<C-g>U<Right>"

local function suits_buffer()
  return vim.bo.buftype == "" and vim.bo.filetype ~= "gitcommit" and not big_files.is_big(0)
end

local function is_on()
  return suits_buffer() and fn.mode() == "i" and not repeated_text.is_in_macro()
end

local function text_around_cursor()
  local line, col = api.nvim_get_current_line(), api.nvim_win_get_cursor(0)[2]
  return line:sub(1, col), line:sub(col + 1)
end

local function has_room(before, after)
  local next_char = after:sub(1, 1)
  if vim.tbl_contains(delimiters.quotes, next_char) then
    return delimiters.leaves_open(before, next_char)
  end
  return next_char == "" or next_char:find("[%s%)%]},;:.!?>]") ~= nil
end

local function open_bracket(opener, before, after)
  local closes = has_room(before, after) and not brackets.has_spare_closer(before, after, opener)
  return closes and opener .. brackets.closers[opener] .. left or opener
end

local function close_bracket(opener, before, after)
  local closer = brackets.closers[opener]
  return vim.startswith(after, closer) and not brackets.lacks_closer(before, after, opener) and right or closer
end

local function type_quote(quote, before, after)
  if vim.startswith(after, quote) then
    return right
  end
  return has_room(before, after) and strings.can_start(before, quote) and quote .. quote .. left or quote
end

local function delete_back(before, after)
  local is_pair = brackets.is_empty_pair(before, after) or strings.is_empty(before, after)
  return is_pair and "<BS><Del>" or "<BS>"
end

local function put_closer_on_next_line()
  local cursor = api.nvim_win_get_cursor(0)
  local row, col = cursor[1] - 1, cursor[2]
  api.nvim_buf_set_text(0, row, col, row, col, { "", api.nvim_get_current_line():match("^%s*") })
  api.nvim_win_set_cursor(0, cursor)
end

local function open_block()
  local opens = suits_buffer() and brackets.starts_block(text_around_cursor()) and fn.pumvisible() == 0
    and not strings.is_in_literal()
  if opens then
    put_closer_on_next_line()
  end
  return opens
end

local function break_line()
  return open_block() and "<CR><Cmd>lua require('editing.pairs').indent_new_line()<CR>" or "<CR>"
end

function M.indent_new_line()
  local line = fn.line(".")
  indent.indent_below(line - 1)
  api.nvim_win_set_cursor(0, { line, #fn.getline(line) })
end

local function map(key, desc, choose_keys)
  vim.keymap.set("i", key, function()
    local before, after = text_around_cursor()
    local is_plain = not is_on() or delimiters.ends_with_escape(key == "<BS>" and before:sub(1, -2) or before)
    api.nvim_feedkeys(vim.keycode(is_plain and key or choose_keys(before, after)), "ni", false)
  end, { desc = desc })
end

function M.setup()
  repeated_text.setup(open_block, M.indent_new_line)
  for opener, closer in pairs(brackets.closers) do
    map(opener, "Open Bracket", function(before, after)
      return open_bracket(opener, before, after)
    end)
    map(closer, "Close Bracket", function(before, after)
      return close_bracket(opener, before, after)
    end)
  end
  for _, quote in ipairs(delimiters.quotes) do
    map(quote, "Quote", function(before, after)
      return type_quote(quote, before, after)
    end)
  end
  map("<BS>", "Delete Back, With an Empty Pair", delete_back)
  map("<CR>", "New Line, Opening Brackets", break_line)
end

return M
