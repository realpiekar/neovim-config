local api = vim.api
local words = require("text")
local M = {}

function M.clamp(value, low, high)
  return math.max(low, math.min(value, high))
end

function M.clean_lines(text)
  local source = type(text) == "table" and table.concat(text, "\n") or text or ""
  return vim.tbl_map(words.clean, vim.split(source, "\n", { plain = true, trimempty = true }))
end

local function wrap_line(text, width)
  if api.nvim_strwidth(text) <= width then
    return { text }
  end
  local indent = words.take(text:match("^%s*"), math.floor(width / 2))
  local lines, line, used = {}, indent, #indent
  local function flush()
    lines[#lines + 1] = line
    line, used = indent, #indent
  end
  for gap, word in text:gmatch("(%s*)(%S+)") do
    local size = api.nvim_strwidth(word)
    if used > #indent and used + #gap + size > width then
      flush()
    elseif used > #indent then
      line, used = line .. gap, used + #gap
    end
    while used + size > width do
      local head, rest = words.take(word, width - used)
      line, word, size = line .. head, rest, api.nvim_strwidth(rest)
      flush()
    end
    line, used = line .. word, used + size
  end
  flush()
  return lines
end

function M.wrap(lines, width)
  local wrapped = {}
  for _, line in ipairs(lines) do
    vim.list_extend(wrapped, wrap_line(line, width))
  end
  return wrapped
end

function M.widest(lines)
  local width = 0
  for _, line in ipairs(lines) do
    width = math.max(width, api.nvim_strwidth(line))
  end
  return width
end

function M.scrollbar(row, top, shown, total)
  if total <= shown then
    return " "
  end
  local size = math.max(1, math.floor(shown * shown / total + 0.5))
  local first = math.floor((top - 1) * (shown - size) / (total - shown) + 0.5) + 1
  return row >= first and row < first + size and "▐" or " "
end

function M.join_chunks(row)
  local texts, spans, cells = {}, {}, {}
  local column, byte = 1, 0
  for index, chunk in ipairs(row) do
    local text, group, target = chunk[1], chunk[2], chunk[3]
    local next_column = column + api.nvim_strwidth(text)
    local next_byte = byte + #text
    texts[index] = text
    spans[index] = { first = byte, last = next_byte, group = group }
    if target then
      cells[#cells + 1] = { first = column, last = next_column - 1, target = target }
    end
    column = next_column
    byte = next_byte
  end
  return table.concat(texts), spans, cells
end

function M.text_width(natural, columns)
  return M.clamp(natural, math.min(40, columns - 6), math.min(80, columns - 6))
end

function M.centered(height, width, rows, columns)
  return {
    row = math.max(0, math.floor((rows - height) / 2)),
    col = math.max(0, math.floor((columns - width) / 2)),
    width = width - 2,
  }
end

function M.beside(spot, height, width, rows, columns)
  local row, col = spot.row, M.clamp(spot.col - 1, 0, columns - width)
  if row + height <= rows then
    return row, col
  elseif spot.row - 1 - height >= 0 then
    return spot.row - 1 - height, col
  elseif spot.col + width <= columns then
    col = spot.col
  elseif spot.col - 1 - width >= 0 then
    col = spot.col - 1 - width
  end
  return math.max(0, rows - height), col
end

return M
