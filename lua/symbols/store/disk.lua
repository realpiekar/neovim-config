local M = {}

function M.read(path)
  local file = io.open(path, "rb")
  if not file then
    return
  end
  local content = file:read("*a")
  file:close()
  return content
end

function M.write(path, content)
  local temporary = ("%s.%d.tmp"):format(path, vim.uv.os_getpid())
  local file = assert(io.open(temporary, "wb"))
  local ok = file:write(content) and file:close()
  assert(ok and vim.uv.fs_rename(temporary, path), "Could not write " .. path)
end

return M
