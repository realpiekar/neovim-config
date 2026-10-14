local uv = vim.uv
local M = {}

function M.read(path)
  local file = io.open(path, "rb")
  if file then
    local text = file:read("*a")
    file:close()
    return text and (text:gsub("\n$", ""))
  end
end

function M.exists(path)
  return uv.fs_lstat(path) ~= nil
end

function M.stamp(path)
  local stat = uv.fs_lstat(path)
  return stat and table.concat({ stat.size, stat.mtime.sec, stat.mtime.nsec }, ":") or "-"
end

function M.full_path(path, base)
  path = vim.fs.normalize(path, { expand_env = false })
  local is_absolute = path:find("^/") or path:find("^%a:/")
  return is_absolute and path or vim.fs.normalize(base .. "/" .. path, { expand_env = false })
end

return M
