local api = vim.api
local M = {}
local byte_order_mark = "\239\187\191"
local line_ends = { unix = "\n", dos = "\r\n", mac = "\r" }

local function swap_byte_pairs(bytes)
  return (bytes:gsub("(.)(.)", "%2%1"))
end

local function convert(bytes, from, to)
  if from == to then
    return bytes
  elseif from == "utf-16" then
    return convert(swap_byte_pairs(bytes), "utf-16le", to)
  elseif to == "utf-16" then
    return swap_byte_pairs(convert(bytes, from, "utf-16le"))
  end
  return vim.iconv(bytes, from, to) or error(("Cannot convert %s to %s"):format(from, to), 0)
end

local function replace_in_lines(lines, from, to)
  return vim.tbl_map(function(line)
    return (line:gsub(from, to))
  end, lines)
end

local function ended_lines(text)
  return #text.lines - (text.eol and 0 or 1)
end

local function split_line_ends(text)
  local ended, returns = ended_lines(text), 0
  for index = 1, ended do
    returns = returns + (text.lines[index]:sub(-1) == "\r" and 1 or 0)
  end
  text.mixed = returns > 0 and returns < ended
  if returns == ended then
    text.ending = "\r\n"
    for index = 1, returns do
      text.lines[index] = text.lines[index]:sub(1, -2)
    end
  end
end

local function parse(bytes, format, mixed)
  local text = { ending = format.name == "mac" and "\r" or "\n", mixed = mixed }
  bytes = convert(bytes, format.encoding, "utf-8")
  text.bom = format.marked and vim.startswith(bytes, byte_order_mark)
  text.lines = vim.split(text.bom and bytes:sub(#byte_order_mark + 1) or bytes, text.ending, { plain = true })
  text.eol = text.lines[#text.lines] == ""
  if text.eol then
    table.remove(text.lines)
  end
  if format.name == "dos" and not mixed then
    split_line_ends(text)
  elseif format.name == "mac" then
    text.lines = replace_in_lines(text.lines, "\n", "\r")
  end
  return text
end

function M.format_of(buf)
  local options = vim.bo[buf]
  local encoding = options.fileencoding == "" and "utf-8" or options.fileencoding
  return {
    name = options.fileformat,
    encoding = encoding,
    marked = options.bomb and encoding:find("^u[tc][fs]") ~= nil,
  }
end

function M.parse_both(one, two, format)
  local first, second = parse(one, format, false), parse(two, format, false)
  if first.mixed or second.mixed then
    return parse(one, format, true), parse(two, format, true)
  end
  return first, second
end

function M.to_bytes(text, format)
  local lines = text.ending == "\r" and replace_in_lines(text.lines, "\r", "\n") or text.lines
  local bytes = table.concat(lines, text.ending) .. (text.eol and #lines > 0 and text.ending or "")
  return convert((text.bom and byte_order_mark or "") .. bytes, "utf-8", format.encoding)
end

function M.read_buffer(buf, index)
  local options, format = vim.bo[buf], M.format_of(buf)
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  if #lines == 1 and lines[1] == "" and api.nvim_buf_call(buf, vim.fn.wordcount).bytes == 0 then
    lines = {}
  end
  local bom = format.marked and index.bom
  if format.marked and not bom and lines[1] then
    lines[1] = byte_order_mark .. lines[1]
  end
  local fixed = options.modified and options.fixendofline and not options.binary
  local text = { lines = lines, bom = bom, eol = options.endofline or fixed or false, ending = line_ends[format.name] }
  if index.mixed then
    text.ending = "\n"
    for lnum = 1, ended_lines(text) do
      lines[lnum] = lines[lnum] .. "\r"
    end
  end
  return text
end

return M
