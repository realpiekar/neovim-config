local text = require("text")

local M = {}

local ellipsis = "…"
local columns_after_match = 10
local longest_character_bytes = 4

function M.last_columns(line, columns)
  if text.width(line) <= columns then
    return line
  end
  local reversed = vim.fn.reverse(vim.fn.split(line:sub(-columns * longest_character_bytes), "\\zs"))
  local kept = text.take(table.concat(reversed), columns - 1)
  return ellipsis .. table.concat(vim.fn.reverse(vim.fn.split(kept, "\\zs")))
end

local function is_plain(line)
  return not line:find("[%c\128-\255]")
end

local function fits_as_it_is(parts, columns)
  local bytes = 0
  for _, part in ipairs(parts) do
    if not is_plain(part.text) then
      return false
    end
    bytes = bytes + #part.text
  end
  return bytes <= columns
end

local function cut_end(parts, columns)
  local left, kept = columns, {}
  for index, part in ipairs(parts) do
    local shown = part.text:sub(1, columns * longest_character_bytes)
    local is_last = index == #parts
    if text.width(shown) > left or text.width(shown) == left and not is_last then
      table.insert(kept, { text = text.take(shown, left - 1) .. ellipsis, matched = part.matched })
      break
    end
    left = left - text.width(shown)
    table.insert(kept, { text = shown, matched = part.matched })
  end
  return kept
end

function M.around_match(parts, columns, keeps_indent)
  local before, match = parts[1], parts[2]
  if not keeps_indent then
    before.text = before.text:gsub("^%s+", "")
  end
  if fits_as_it_is(parts, columns) then
    return parts
  end
  for _, part in ipairs(parts) do
    part.text = text.clean(part.text)
  end
  if match and text.width(before.text) + text.width(match.text) + columns_after_match > columns then
    before.text = M.last_columns(before.text, math.floor(columns / 3))
  end
  return cut_end(parts, columns)
end

return M
