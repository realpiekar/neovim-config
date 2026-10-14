local band, bor, lshift = bit.band, bit.bor, bit.lshift
local byte = string.byte
local M = {}

local slash, dot, lower_a, lower_z = byte("/.az", 1, -1)
local letter_count, other_count = 26, 6
local named_by_folder = { index = true, __init__ = true, init = true, mod = true, main = true }

function M.new()
  return { count = 0, text = {}, lower = {}, letters = {}, name_letters = {}, first = {}, stem = {}, short = {}, folder = {}, place = {} }
end

local flag_of = {}
for code = 0, 255 do
  local is_letter = code >= lower_a and code <= lower_z
  flag_of[code] = lshift(1, is_letter and code - lower_a or letter_count + code % other_count)
end

function M.flags(text, from, to)
  local flags = 0
  for at = from, to do
    flags = bor(flags, flag_of[byte(text, at)])
  end
  return flags
end

function M.holds(flags, needed)
  return band(flags, needed) == needed
end

local function name_range(text)
  local size = #text
  local first, stem, short = 1, size, size
  for at = size, 1, -1 do
    local code = byte(text, at)
    if code == slash then
      first = at + 1
      break
    elseif code == dot and at > 1 and byte(text, at - 1) ~= slash then
      stem = stem == size and at - 1 or stem
      short = at - 1
    end
  end
  return first, stem, short
end

local function folder_start(lower, first, stem)
  if first == 1 or not named_by_folder[lower:sub(first, stem)] then
    return false
  end
  local start = first - 1
  while start > 1 and byte(lower, start - 1) ~= slash do
    start = start - 1
  end
  return start
end

function M.add(list, text, is_name)
  local lower, count = text:lower(), list.count + 1
  local first, stem, short = 1, #text, #text
  if not is_name then
    first, stem, short = name_range(text)
  end
  local own = M.flags(lower, first, #text)
  list.count, list.text[count], list.lower[count], list.place[text] = count, text, lower, count
  list.first[count], list.stem[count], list.short[count] = first, stem, short
  list.name_letters[count] = own
  list.letters[count] = bor(own, M.flags(lower, 1, first - 1))
  list.folder[count] = not is_name and folder_start(lower, first, stem)
end

return M
