local M = {}

M.closers = { ["("] = ")", ["["] = "]", ["{"] = "}" }

local function without_strings(text)
  return (text:gsub("\\.", ""):gsub('"[^"]*"', ""):gsub("'[^']*'", ""):gsub("`[^`]*`", ""))
end

local function count_unmatched(text, opener, closer)
  local depth = 0
  for char in text:gmatch("[" .. vim.pesc(opener .. closer) .. "]") do
    depth = char == opener and depth + 1 or math.max(0, depth - 1)
  end
  return depth
end

local function count_open(before, opener)
  return count_unmatched(without_strings(before), opener, M.closers[opener])
end

local function count_closed(after, opener)
  return count_unmatched(without_strings(after):reverse(), M.closers[opener], opener)
end

function M.has_spare_closer(before, after, opener)
  return count_closed(after, opener) > count_open(before, opener)
end

function M.lacks_closer(before, after, opener)
  return count_closed(after, opener) < count_open(before, opener)
end

function M.is_empty_pair(before, after)
  return after ~= "" and M.closers[before:sub(-1)] == after:sub(1, 1)
end

function M.starts_block(before, after)
  if M.is_empty_pair(before, after) then
    return true
  end
  local ends_with_parameters = before:find("{[^{}]*[=-]>%s*$") ~= nil
    or vim.bo.filetype == "swift" and before:find("{[^{}]*%sin%s*$") ~= nil
  return ends_with_parameters and vim.startswith(after, "}")
end

return M
