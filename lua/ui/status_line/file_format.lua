local M = {}

local endings = { dos = "CRLF", mac = "CR" }
local encoding_names = { latin1 = "ISO-8859-1" }

function M.line_ending(buf)
  return endings[vim.bo[buf].fileformat]
end

function M.encoding(buf)
  local options = vim.bo[buf]
  local encoding = options.fileencoding
  if encoding == "" or encoding == "utf-8" then
    return options.bomb and "UTF-8 with BOM" or nil
  end
  return encoding_names[encoding] or encoding:upper()
end

function M.final_newline(buf)
  local options = vim.bo[buf]
  local is_added_by_saving = options.fixendofline and not options.binary
  return not options.endofline and is_added_by_saving and "No final newline" or nil
end

return M
