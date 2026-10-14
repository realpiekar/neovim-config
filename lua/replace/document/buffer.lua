local api = vim.api
local big_files = require("big_files")
local positions = require("replace.edits").positions

local M = {}

local function split(text)
  return vim.split(text, "\n", { plain = true })
end

local function text_of(buf)
  local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  return text .. (vim.bo[buf].endofline and "\n" or "")
end

local function has_null_bytes(buf)
  return vim.iter(api.nvim_buf_get_lines(buf, 0, -1, false)):any(function(line)
    return line:find("\n", 1, true) ~= nil
  end)
end

function M.read(buf)
  if big_files.is_big(buf) then
    return nil, "too big"
  elseif vim.bo[buf].readonly or not vim.bo[buf].modifiable then
    return nil, "read-only"
  elseif has_null_bytes(buf) then
    return nil, "binary"
  end
  local text = text_of(buf)
  if #text > big_files.max_bytes or big_files.has_long_line(text) then
    return nil, "too big"
  end
  return { buf = buf, path = api.nvim_buf_get_name(buf), text = text, has_unsaved_text = vim.bo[buf].modified }
end

function M.start_undo_step(buf)
  vim.bo[buf].undolevels = vim.bo[buf].undolevels
end

local function change_end_of_text(buf, place, replacement)
  local last_line = api.nvim_buf_get_lines(buf, place.row, place.row + 1, false)[1] or ""
  local tail = last_line:sub(1, place.column) .. replacement
  local ends_line = vim.endswith(tail, "\n")
  local lines = tail == "" and place.row > 0 and {} or split(ends_line and tail:sub(1, -2) or tail)
  api.nvim_buf_set_lines(buf, place.row, -1, false, lines)
  vim.bo[buf].endofline = ends_line or #lines == 0
end

local function change(buf, place, replacement)
  if place.end_row == api.nvim_buf_line_count(buf) then
    change_end_of_text(buf, place, replacement)
  else
    api.nvim_buf_set_text(buf, place.row, place.column, place.end_row, place.end_column, split(replacement))
  end
end

function M.edit(document, edits)
  local places = positions(document.text, edits)
  M.start_undo_step(document.buf)
  for index = #edits, 1, -1 do
    change(document.buf, places[index], edits[index].replacement)
  end
end

function M.save(buf)
  return api.nvim_buf_call(buf, function()
    local adds_line_break = vim.bo.fixendofline
    vim.bo.fixendofline = false
    local ok, problem = pcall(vim.cmd, "silent lockmarks update!")
    vim.bo.fixendofline = adds_line_break
    if not ok then
      return problem:match("E%d+: ([^\n]*)") or problem
    elseif vim.bo.modified then
      return "some characters do not fit " .. vim.bo.fileencoding
    end
  end)
end

return M
