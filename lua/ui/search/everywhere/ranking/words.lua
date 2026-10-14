local byte = string.byte
local M = {}

local zero, nine, upper_a, upper_z, lower_a, lower_z = byte("09AZaz", 1, -1)
local last_ascii = 127

function M.is_separator(code)
  return code < zero or (code > nine and code < upper_a) or (code > upper_z and code < lower_a)
    or (code > lower_z and code <= last_ascii)
end

local is_separator = M.is_separator

local function is_upper(code)
  return code >= upper_a and code <= upper_z
end

function M.starts(text, at, first)
  if at == first then
    return true
  end
  local before, here = byte(text, at - 1), byte(text, at)
  if is_separator(before) then
    return not is_separator(here)
  elseif not is_upper(here) then
    return false
  elseif not is_upper(before) then
    return true
  end
  local after = byte(text, at + 1)
  return after ~= nil and after >= lower_a and after <= lower_z
end

function M.ends(text, at, last)
  return at == last or is_separator(byte(text, at + 1)) or M.starts(text, at + 1, 1)
end

function M.count(text, from, to)
  local count = 0
  for at = from, to do
    count = count + (M.starts(text, at, from) and 1 or 0)
  end
  return count
end

function M.trim(text, from, to)
  while from < to and is_separator(byte(text, from)) do
    from = from + 1
  end
  while to > from and is_separator(byte(text, to)) do
    to = to - 1
  end
  return from, to
end

return M
