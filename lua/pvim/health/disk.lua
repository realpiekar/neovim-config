local M = {}

local folders = {
  { name = "state", lost = "remembering the theme, recent files and searches" },
  { name = "data", lost = "installing plugins and parsers" },
  { name = "cache", lost = "the colours of this editor in the diffs of search windows" },
}
local watch_limits = {
  ENOSPC = { setting = "fs.inotify.max_user_watches", enough = 524288 },
  EMFILE = { setting = "fs.inotify.max_user_instances", enough = 1024 },
}
local watch_lost = "Does not work: showing files changed by other programs without a reload"

local function find_blocked_folder(path)
  while not vim.uv.fs_stat(path) do
    path = vim.fs.dirname(path)
  end
  return not vim.uv.fs_access(path, "W") and path or nil
end

local function access_advice(blocked_folder, home)
  local below_home = vim.fs.relpath(home, blocked_folder)
  if below_home and below_home ~= "." then
    return ('Run `sudo chown -R "$USER" %s`'):format(vim.fn.shellescape(blocked_folder))
  end
  return ("You may not write to %s, choose a folder in your home folder with the XDG variables"):format(blocked_folder)
end

function M.judge_folder(folder, path, blocked_folder, home)
  if not blocked_folder then
    return { level = "ok", text = ("The %s folder is writable: %s"):format(folder.name, path) }
  end
  return {
    level = "error", text = ("The %s folder is not writable: %s\nDoes not work: %s"):format(folder.name, path, folder.lost),
    advice = access_advice(blocked_folder, home),
  }
end

local function try_to_watch(path)
  local watcher = assert(vim.uv.new_fs_event())
  local started, _, problem = watcher:start(path, {}, function() end)
  watcher:close()
  return not started and problem or nil
end

local function read_setting(setting)
  local file = io.open("/proc/sys/" .. setting:gsub("%.", "/"))
  local value = file and file:read("*n")
  if file then
    file:close()
  end
  return value
end

function M.judge_watching(problem, read_limit)
  local limit = watch_limits[problem]
  local present = limit and read_limit(limit.setting)
  if not problem then
    return { level = "ok", text = "Changes made by other programs are noticed" }
  elseif not present then
    return { level = "error", text = ("Files cannot be watched: %s\n%s"):format(problem, watch_lost) }
  end
  local setting = ("%s=%d"):format(limit.setting, math.max(limit.enough, 2 * present))
  return {
    level = "error",
    text = ("Files cannot be watched, the system limit is used up: %s=%d\n%s"):format(limit.setting, present, watch_lost),
    advice = {
      ("Run `echo %s | sudo tee /etc/sysctl.d/90-inotify.conf && sudo sysctl --system`"):format(setting),
      "Then restart Neovim",
    },
  }
end

function M.check()
  local findings = vim.tbl_map(function(folder)
    local path = vim.fn.stdpath(folder.name)
    return M.judge_folder(folder, path, find_blocked_folder(path), vim.uv.os_homedir())
  end, folders)
  local unwatched_folder = vim.fs.dirname(vim.fn.tempname())
  table.insert(findings, M.judge_watching(try_to_watch(unwatched_folder), read_setting))
  return findings
end

return M
