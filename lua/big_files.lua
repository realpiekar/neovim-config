local api = vim.api
local M = {}

local scanned_lines = 20000
local longest_highlighted_line_bytes = 10000

M.filetype = "bigfile"
M.max_bytes = 1.5 * 1024 * 1024

function M.is_big(buf)
  return vim.bo[buf].filetype == M.filetype
end

function M.language(buf)
  if M.is_big(buf) then
    return vim.b[buf].big_file_language or ""
  end
  return vim.bo[buf].filetype
end

function M.has_line_over(buf, bytes)
  return vim.iter(api.nvim_buf_get_lines(buf, 0, scanned_lines, false)):any(function(line)
    return #line > bytes
  end)
end

function M.has_long_line(text)
  local line_start = 1
  while #text - line_start >= longest_highlighted_line_bytes do
    local line_break = text:find("\n", line_start, true) or #text + 1
    if line_break - line_start > longest_highlighted_line_bytes then
      return true
    end
    line_start = line_break + 1
  end
  return false
end

function M.is_too_big(buf)
  return vim.fn.getfsize(api.nvim_buf_get_name(buf)) > M.max_bytes
    or M.has_line_over(buf, longest_highlighted_line_bytes)
end

function M.has_big_text(buf)
  return api.nvim_buf_get_offset(buf, api.nvim_buf_line_count(buf)) > M.max_bytes
    or M.has_line_over(buf, longest_highlighted_line_bytes)
end

function M.filetype_for_long_lines(path, buf)
  local on_disk = path == vim.fs.normalize(api.nvim_buf_get_name(buf))
  if on_disk and not M.is_big(buf) and M.has_line_over(buf, longest_highlighted_line_bytes) then
    return M.filetype
  end
end

return M
