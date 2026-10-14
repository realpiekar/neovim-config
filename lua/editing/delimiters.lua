local M = {}

M.quotes = { '"', "'", "`" }

local comes_in_runs = { ["*"] = true, ["_"] = true }
local appears_in_words = { ["'"] = true, ["_"] = true }

local function is_word(char)
  return char:find("^[%w\128-\255]") ~= nil
end

local function is_blank(char)
  return char == "" or char:find("%s") ~= nil
end

function M.ends_with_escape(text)
  return #text:match("\\*$") % 2 == 1
end

local function delimits(text, char, first, last)
  local before, after = text:sub(first - 1, first - 1), text:sub(last + 1, last + 1)
  if appears_in_words[char] and is_word(before) and is_word(after) then
    return false
  elseif comes_in_runs[char] and is_blank(before) and is_blank(after) then
    return false
  end
  return not M.ends_with_escape(text:sub(1, first - 1))
end

function M.find(text, char)
  local pattern = vim.pesc(char) .. (comes_in_runs[char] and "+" or "")
  local found = {}
  local first, last = text:find(pattern)
  while first do
    if delimits(text, char, first, last) then
      table.insert(found, { col = first - 1, end_col = last })
    end
    first, last = text:find(pattern, last + 1)
  end
  return found
end

function M.leaves_open(text, quote)
  return #M.find(text, quote) % 2 == 1
end

return M
