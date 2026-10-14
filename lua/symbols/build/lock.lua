local M = {}

local uv = vim.uv
local retry_ms, longest_wait_ms = 50, 10 * 60 * 1000

local function path(directory)
  return directory .. "/lock"
end

local function owner(directory)
  local file = io.open(path(directory))
  local pid = file and tonumber(file:read(20) or "")
  if file then
    file:close()
  end
  return pid
end

local function is_running(pid)
  return pid ~= nil and uv.kill(pid, 0) == 0
end

local function try(directory)
  local own = ("%s.%d"):format(path(directory), uv.os_getpid())
  vim.fn.writefile({ tostring(uv.os_getpid()) }, own)
  local taken = uv.fs_link(own, path(directory))
  uv.fs_unlink(own)
  return taken
end

function M.is_held(directory)
  return is_running(owner(directory))
end

function M.take(directory)
  local taken = false
  vim.wait(longest_wait_ms, function()
    taken = try(directory)
    if not taken and not M.is_held(directory) then
      uv.fs_unlink(path(directory))
    end
    return taken
  end, retry_ms)
  return taken
end

function M.release(directory)
  if owner(directory) == uv.os_getpid() then
    uv.fs_unlink(path(directory))
  end
end

return M
