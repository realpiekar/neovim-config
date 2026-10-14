local uv = vim.uv
local M = {}
local check_delay_ms = 200
local watchers = {}
local operation_files = {
  "MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "BISECT_LOG", "rebase-merge", "rebase-apply", "sequencer",
}

local function signature(repo)
  local file = io.open(repo.gitdir .. "/HEAD")
  local ref = file and (file:read("*l") or ""):match("^ref: (.+)$")
  if file then
    file:close()
  end
  local parts = {}
  local paths = {
    repo.gitdir .. "/HEAD", repo.gitdir .. "/index", repo.commondir .. "/" .. (ref or "HEAD"),
    repo.commondir .. "/packed-refs", repo.commondir .. "/reftable/tables.list",
  }
  for _, name in ipairs(operation_files) do
    paths[#paths + 1] = repo.gitdir .. "/" .. name
  end
  for _, path in ipairs(paths) do
    local stat = uv.fs_stat(path)
    parts[#parts + 1] = stat and ("%d:%d:%d:%d"):format(stat.ino, stat.size, stat.mtime.sec, stat.mtime.nsec) or "-"
  end
  return table.concat(parts, " ")
end

local function check(watcher)
  local current = signature(watcher.repo)
  if watcher.signature ~= current then
    watcher.signature = current
    for _, on_change in pairs(watcher.listeners) do
      on_change(watcher.repo.gitdir)
    end
  end
end

local function start(repo)
  local watcher = { repo = repo, listeners = {}, events = uv.new_fs_event(), timer = uv.new_timer() }
  watchers[repo.gitdir] = watcher
  local check_soon = vim.schedule_wrap(function()
    if watchers[repo.gitdir] == watcher then
      check(watcher)
    end
  end)
  watcher.events:start(repo.gitdir, {}, function()
    if not watcher.timer:is_active() then
      watcher.timer:start(check_delay_ms, 0, check_soon)
    end
  end)
  watcher.signature = signature(repo)
  return watcher
end

function M.watch(repo, listener, on_change)
  local watcher = watchers[repo.gitdir] or start(repo)
  watcher.listeners[listener] = on_change
end

function M.unwatch(gitdir, listener)
  local watcher = watchers[gitdir]
  if not watcher then
    return
  end
  watcher.listeners[listener] = nil
  if not next(watcher.listeners) then
    watcher.events:close()
    watcher.timer:close()
    watchers[gitdir] = nil
  end
end

function M.check_root(root)
  for _, watcher in pairs(watchers) do
    if watcher.repo.toplevel == root then
      check(watcher)
    end
  end
end

return M
