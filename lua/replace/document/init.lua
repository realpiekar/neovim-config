local buffer = require("replace.document.buffer")
local edits_of = require("replace.edits")
local file = require("replace.document.file")

local api = vim.api
local M = {}

function M.open_buffers()
  local buffers = {}
  for _, buf in ipairs(api.nvim_list_bufs()) do
    local path = api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" and vim.uv.fs_realpath(api.nvim_buf_get_name(buf))
    if path then
      buffers[path] = buf
    end
  end
  return buffers
end

local function is_same_text(document, on_disk)
  local encoding = vim.bo[document.buf].fileencoding
  return on_disk.text == document.text
    or encoding ~= "" and vim.iconv(on_disk.text, encoding, "utf-8") == document.text
end

local function compare_with_disk(document)
  local on_disk, problem = file.read(vim.uv.fs_realpath(document.path) or document.path)
  if not on_disk then
    return nil, problem
  elseif not is_same_text(document, on_disk) then
    return nil, "changed on disk"
  end
  document.is_plain = on_disk.is_plain and on_disk.text == document.text
  return document
end

local function read_closed(path)
  local document, problem = file.read(path)
  if document and document.stat.nlink > 1 then
    return nil, "has hard links"
  end
  return document, problem
end

function M.read(place, buffers)
  local buf = place.buf or buffers[place.file]
  if not buf then
    return read_closed(place.file)
  elseif not api.nvim_buf_is_loaded(buf) then
    return nil, "closed"
  end
  local document, problem = buffer.read(buf)
  if document and not document.has_unsaved_text then
    return compare_with_disk(document)
  end
  return document, problem
end

function M.change(document, edits)
  if not document.buf then
    return file.write(document, edits_of.apply(document.text, edits))
  end
  buffer.edit(document, edits)
  if not document.has_unsaved_text then
    return buffer.save(document.buf)
  end
end

return M
