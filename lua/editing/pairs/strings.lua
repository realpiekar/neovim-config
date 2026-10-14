local api = vim.api
local delimiters = require("editing.delimiters")
local literal = require("editing.literal")
local M = {}

local python_prefix, identifier = "^[rbuftRBUFT][rbuftRBUFT]?$", "^[%a_$][%w_$]*$"
local prefixes = {
  javascript = { ["`"] = identifier },
  javascriptreact = { ["`"] = identifier },
  python = { ['"'] = python_prefix, ["'"] = python_prefix },
  rust = { ['"'] = "^[bcr]r?$", ["'"] = "^b$" },
  scala = { ['"'] = identifier },
  typescript = { ["`"] = identifier },
  typescriptreact = { ["`"] = identifier },
}

local opens_only_after = {
  rust = { ["'"] = "[(%[=|b]>?%s*$" },
  vim = { ['"'] = "%S" },
}

local reader_macros = { clojure = true, fennel = true, lisp = true, query = true, racket = true, scheme = true }

local function follows_word(before, quote)
  local word = before:match("[%w_\128-\255]+$")
  local prefix = (prefixes[vim.bo.filetype] or {})[quote]
  return word ~= nil and not (prefix and word:find(prefix))
end

local function suits_filetype(before, quote)
  local filetype = vim.bo.filetype
  if reader_macros[filetype] and quote ~= '"' then
    return false
  end
  local needed = (opens_only_after[filetype] or {})[quote]
  return not needed or before:find(needed) ~= nil
end

function M.is_in_literal()
  local line, col = unpack(api.nvim_win_get_cursor(0))
  return literal.is_between_its_characters(line - 1, col)
end

function M.can_start(before, quote)
  return before:sub(-1) ~= quote and not follows_word(before, quote) and suits_filetype(before, quote)
    and not delimiters.leaves_open(before, quote) and not M.is_in_literal()
end

function M.is_empty(before, after)
  local quote = before:sub(-1)
  return vim.tbl_contains(delimiters.quotes, quote) and vim.startswith(after, quote)
    and delimiters.leaves_open(before, quote)
end

return M
