local api, fn = vim.api, vim.fn
local revision_buffer = require("diff.revision_buffer")
local M = {}

function M.short_hashes(revision)
  return (revision:gsub("%f[%w](%x%x%x%x%x%x%x%x)%x+%f[%W]", "%1"))
end

function M.revision(buf)
  local side = revision_buffer.parse(api.nvim_buf_get_name(buf))
  return side and { path = side.path, version = side.revision:find("^:") and "staged" or M.short_hashes(side.revision) }
end

function M.special(buf)
  local kind = vim.bo[buf].buftype
  if kind == "help" then
    return "Help: " .. fn.fnamemodify(api.nvim_buf_get_name(buf), ":t:r")
  elseif kind == "terminal" then
    return "Terminal"
  elseif kind == "quickfix" then
    return "Quickfix"
  end
end

return M
