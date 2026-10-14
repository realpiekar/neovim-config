local words = require("text")

local M = {}

local marks = {
  { bytes = "\239\187\191", encoding = "utf-8" },
  { bytes = "\255\254", encoding = "utf-16le" },
  { bytes = "\254\255", encoding = "utf-16be" },
}

local function mark_of(bytes)
  for _, mark in ipairs(marks) do
    if vim.startswith(bytes, mark.bytes) then
      return mark
    end
  end
  return { bytes = "", encoding = "utf-8" }
end

local function is_plain(format)
  return format.encoding == "utf-8"
end

local function to_utf8(bytes, format)
  if is_plain(format) then
    return bytes
  end
  local text = vim.iconv(bytes, format.encoding, "utf-8")
  return text and vim.iconv(text, "utf-8", format.encoding) == bytes and text or nil
end

function M.decode(bytes)
  local mark = mark_of(bytes)
  local format = { mark = mark.bytes, encoding = mark.encoding, line_break = "\n" }
  local text = to_utf8(bytes:sub(#mark.bytes + 1), format)
  if not text then
    return nil, "unknown encoding"
  elseif text:find("\0", 1, true) then
    return nil, "binary"
  elseif words.only_crlf(text) then
    format.line_break = "\r\n"
    text = text:gsub("\r\n", "\n")
  end
  return text, format
end

function M.encode(text, format)
  if format.line_break ~= "\n" then
    text = text:gsub("\n", format.line_break)
  end
  return format.mark .. (is_plain(format) and text or vim.iconv(text, "utf-8", format.encoding))
end

function M.is_utf8(text)
  local wide = vim.iconv(text, "utf-8", "utf-16le")
  return wide ~= nil and vim.iconv(wide, "utf-16le", "utf-8") == text
end

return M
