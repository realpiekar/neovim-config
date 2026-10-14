local M = {}

local watchers = {}
local created_paths = {}

local function close_except(directories)
  for path, watcher in pairs(watchers) do
    if not directories[path] then
      watcher:close()
      watchers[path] = nil
    end
  end
end

local function start(path, options, on_change)
  local watcher = vim.uv.new_fs_event()
  watcher:start(path, { recursive = options.recursive }, function(_, name, events)
    if options.reports_created and name and events.rename then
      created_paths[path .. "/" .. name] = true
    end
    on_change()
  end)
  return watcher
end

function M.watch(directories, on_change)
  close_except(directories)
  for path, options in pairs(directories) do
    watchers[path] = watchers[path] or start(path, options, on_change)
  end
end

function M.take_created_directory()
  local paths = created_paths
  created_paths = {}
  for path in pairs(paths) do
    if not watchers[path] and vim.fn.isdirectory(path) == 1 then
      return path
    end
  end
end

return M
