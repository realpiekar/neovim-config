local directories = require("config.disk.directories")
local reload = require("config.disk.reload")
local panel = require("diff.panel")
local registry = require("diff.registry")
local signs = require("diff.signs")
local watchers = require("config.disk.watchers")
local M = {}

local refresh_delay_ms = 200
local can_watch_recursively = vim.fn.has("linux") == 0
local timer = vim.uv.new_timer()
local current_repo = {}

local function watched_repos()
  local repos = registry.roots()
  if current_repo.root then
    repos[current_repo.root] = current_repo.git_dir
  end
  for root in pairs(repos) do
    if vim.fn.isdirectory(root) == 0 then
      repos[root] = nil
    end
  end
  return repos
end

local function nearest_existing_directory(repo)
  local path = repo.root
  if not vim.uv.fs_stat(path) then
    path = repo.git_dir:match("^(.+)/%.git/worktrees/") or path
  end
  while not vim.uv.fs_stat(path) do
    path = vim.fs.dirname(path)
  end
  return path
end

local function leave_removed_directory()
  if not current_repo.root or vim.uv.cwd() then
    return
  end
  local path = nearest_existing_directory(current_repo)
  vim.cmd.cd(vim.fn.fnameescape(path))
  vim.notify("Directory was removed, now in " .. vim.fn.fnamemodify(path, ":~"), vim.log.levels.WARN)
end

local function reload_unmodified_buffers()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local file = vim.api.nvim_buf_get_name(buf)
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" and not vim.bo[buf].modified
      and file ~= "" and vim.uv.fs_stat(file) then
      reload.if_changed(buf)
    end
  end
end

local function refresh_explorers()
  if not package.loaded["snacks.explorer.watch"] then
    return
  end
  for _, picker in ipairs(Snacks.picker.get({ source = "explorer", tab = false })) do
    require("snacks.explorer.tree"):refresh(picker:cwd())
  end
  require("snacks.explorer.watch").refresh()
end

local function refresh()
  leave_removed_directory()
  if watchers.take_created_directory() then
    M.watch()
  end
  reload_unmodified_buffers()
  refresh_explorers()
  for root in pairs(watched_repos()) do
    signs.changed(root)
    panel.changed(root)
  end
  vim.api.nvim_exec_autocmds("User", { pattern = "DiskChanged", modeline = false })
end

local function refresh_later()
  timer:start(refresh_delay_ms, 0, vim.schedule_wrap(function()
    if vim.fn.getcmdwintype() ~= "" then
      refresh_later()
    else
      refresh()
    end
  end))
end

local function on_change()
  if not timer:is_active() then
    refresh_later()
  end
end

function M.watch()
  local repos = watched_repos()
  directories.find(repos, can_watch_recursively, function(found)
    if vim.deep_equal(repos, watched_repos()) then
      watchers.watch(found, on_change)
    end
  end)
end

local function follow_working_directory()
  local cwd = vim.fn.getcwd(-1, -1)
  if not vim.uv.fs_stat(cwd) then
    return
  end
  local command = { "git", "rev-parse", "--show-toplevel", "--absolute-git-dir" }
  vim.system(command, { cwd = cwd, text = true }, vim.schedule_wrap(function(result)
    local root, git_dir = unpack(result.code == 0 and vim.split(vim.trim(result.stdout), "\n") or {})
    if cwd ~= vim.fn.getcwd(-1, -1) or root == current_repo.root then
      return
    end
    current_repo = { root = root, git_dir = git_dir }
    M.watch()
  end))
end

function M.setup()
  vim.api.nvim_create_autocmd("VimEnter", { callback = follow_working_directory })
  vim.api.nvim_create_autocmd("DirChanged", { pattern = "global", callback = follow_working_directory })
end

return M
