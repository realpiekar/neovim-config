local has_word = require("diff.algorithm.tokens").has_word
local M = {}

M.closer_of = { ["("] = ")", ["["] = "]", ["{"] = "}", ["${"] = "}" }
M.closers = { [")"] = true, ["]"] = true, ["}"] = true }

local closing_byte_of = { [("("):byte()] = (")"):byte(), [("["):byte()] = ("]"):byte(), [("{"):byte()] = ("}"):byte() }
local closing_bytes = { [(")"):byte()] = true, [("]"):byte()] = true, [("}"):byte()] = true }
local space_byte = (" "):byte()

function M.match_tokens(tokens)
  local closing, open = {}, {}
  for index, token in ipairs(tokens) do
    if M.closer_of[token.text] then
      open[#open + 1] = index
    elseif M.closers[token.text] and #open > 0 then
      closing[table.remove(open)] = index
    end
  end
  return closing
end

local function find_opening(open, depth, closer)
  while depth > 0 and open.closers[depth] ~= closer do
    depth = depth - 1
  end
  return depth
end

function M.match_rows(lines, skipped)
  local opening, closing = {}, {}
  local open, depth = { closers = {}, rows = {} }, 0
  for row, line in ipairs(lines) do
    local leading = true
    for at = 1, skipped[row] and 0 or #line do
      local byte = line:byte(at)
      if closing_byte_of[byte] then
        depth = depth + 1
        open.closers[depth], open.rows[depth] = closing_byte_of[byte], row
        leading = false
      elseif closing_bytes[byte] then
        local found = find_opening(open, depth, byte)
        if found > 0 and leading then
          opening[row], closing[open.rows[found]] = open.rows[found], row
        end
        depth = found > 0 and found - 1 or depth
        leading = false
      elseif byte > space_byte then
        leading = false
      end
    end
  end
  return opening, closing
end

function M.nesting(lines, first, last)
  local depth, lowest = 0, 0
  for row = first, last do
    for bracket in lines[row]:gmatch("[%(%)%[%]{}]") do
      depth = depth + (M.closer_of[bracket] and 1 or -1)
      lowest = math.min(lowest, depth)
    end
  end
  return depth, lowest
end

function M.only_closes(text)
  return text == "" or M.closers[text:sub(1, 1)] and not has_word(text)
end

return M
