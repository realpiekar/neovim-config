local api, fn, uv = vim.api, vim.fn, vim.uv
local actions = require("git.actions")
local bindings = require("git.window.bindings")
local commit = require("git.window.commit")
local draft = require("git.window.draft")
local events = require("git.window.events")
local git_repo = require("git.repo")
local host = require("git.host")
local input = require("git.window.input")
local layout = require("git.window.layout")
local loader = require("git.window.load")
local log = require("git.log")
local message = require("git.window.message")
local navigation = require("git.window.navigation")
local panes = require("git.window.panes")
local review = require("git.window.review")
local status = require("git.window.status")
local targets = require("git.window.targets")
local M = {}

local windows = {}
local longest_action_ms = 20 * 60000

local Window = setmetatable({
  tick_ms = 3000,
  begin = status.begin,
  finish = status.finish,
  say = status.say,
  refresh = loader.refresh,
  set_filter = loader.set_filter,
  clear_filters = loader.clear_filters,
  toggle_branch_filter = loader.toggle_branch_filter,
  show_hash = loader.show_hash,
  toggle_pane = layout.toggle_pane,
  open_here = input.open_here,
  menu_here = input.menu_here,
  parents = targets.parents,
  children = targets.children,
  go_to_entry = navigation.go_to_entry,
  shown_root = targets.shown_root,
  review = review.review,
  review_shown = review.review_shown,
  review_stash = review.review_stash,
  committing = draft.committing,
  check_state = draft.check_state,
  files_here = commit.files_here,
  toggle_files = commit.toggle_files,
  toggle_amend = message.toggle_amend,
  commit_place = commit.place,
  open_commit = commit.open,
  submit_commit = commit.submit,
  committed = commit.committed,
  uncommitted = commit.uncommitted,
}, { __index = host })
Window.__index = Window

function Window:alive()
  return windows[self.tab] == self and api.nvim_tabpage_is_valid(self.tab)
end

function Window:main_hash()
  return log.main_hash(self.refs)
end

function Window:later(name, delay, action)
  local timer = self.timers[name] or uv.new_timer()
  self.timers[name] = timer
  timer:start(delay, 0, vim.schedule_wrap(function()
    if self:alive() and not timer:is_active() then
      action()
    end
  end))
end

function Window:destroy()
  windows[self.tab] = nil
  loader.stop(self)
  events.stop(self)
  for _, handle in pairs({ self.work, self.reading, self.reading_worktrees }) do
    handle.stop()
  end
  panes.destroy(self)
end

function Window:close()
  if not api.nvim_tabpage_is_valid(self.tab) then
    return
  end
  if #api.nvim_list_tabpages() == 1 then
    vim.cmd("tabnew | tabprevious")
  end
  vim.cmd.tabclose(api.nvim_tabpage_get_number(self.tab))
  if self.origin and api.nvim_tabpage_is_valid(self.origin) then
    api.nvim_set_current_tabpage(self.origin)
  end
end

local function new_window(repo, origin_file)
  return setmetatable({
    repo = repo, origin = api.nvim_get_current_tabpage(), origin_file = origin_file,
    open_review = M.open_review, explore = M.explore, open_window = M.open,
    refs = { head = {}, locals = {}, remotes = {}, tags = {}, stashes = {}, remote_names = {} },
    worktrees = {}, all_commits = {}, folds = {}, filter = {}, wanted = {}, shape = {}, running = {}, timers = {},
    next_worktrees = 0,
  }, Window)
end

local function open_tab(window, name)
  vim.cmd.tabnew()
  window.tab = api.nvim_get_current_tabpage()
  windows[window.tab] = window
  vim.t.git_window = true
  vim.t.tab_title = "Git: " .. name
  local win, empty = api.nvim_get_current_win(), api.nvim_get_current_buf()
  api.nvim_win_set_buf(win, window.log.buf)
  api.nvim_buf_delete(empty, { force = true })
  window.log:attach(win)
  vim.w[win].snacks_main = true
  vim.cmd.tcd(fn.fnameescape(window.repo.root))
end

local function start(repo, origin_file)
  local window, name = new_window(repo, origin_file), vim.fs.basename(repo.root)
  panes.create(window, "Git " .. name)
  message.prepare(window)
  open_tab(window, name)
  bindings.bind(window)
  events.start(window)
  layout.arrange(window)
  loader.load(window, true)
  return window
end

api.nvim_create_autocmd("VimLeavePre", {
  callback = function()
    if git_repo.is_acting() then
      api.nvim_echo({ { "Waiting for Git to finish. Ctrl+C quits at once." } }, false, {})
      vim.cmd.redraw()
      vim.wait(longest_action_ms, function()
        return not git_repo.is_acting()
      end, 20)
    end
  end,
})

local function open_window(root)
  for _, window in pairs(windows) do
    if window.repo.root == root and window:alive() then
      api.nvim_set_current_tabpage(window.tab)
      return window
    end
  end
end

function M.open(dir, file, opened)
  git_repo.open(dir, function(repo, problem)
    if problem then
      local text = uv.fs_stat(dir) and "Not a Git repository: " .. dir or "The current folder does not exist any more"
      return vim.notify(text, vim.log.levels.WARN)
    end
    local window = open_window(repo.root)
    if not window then
      window = start(repo, file and vim.fs.relpath(repo.root, uv.fs_realpath(file) or file))
    end
    if opened then
      opened(window)
    end
  end)
end

local function open_beside_file(opened)
  local file = vim.bo.buftype == "" and api.nvim_buf_get_name(0) or ""
  if file ~= "" and uv.fs_stat(vim.fs.dirname(file)) then
    return M.open(vim.fs.dirname(file), file, opened)
  end
  M.open(fn.getcwd(), nil, opened)
end

function M.toggle()
  local window = windows[api.nvim_get_current_tabpage()]
  if window then
    return window:close()
  end
  open_beside_file()
end

function M.commit()
  local current = windows[api.nvim_get_current_tabpage()]
  if current then
    return actions.run("commit_files", current)
  end
  open_beside_file(function(window)
    window.commit_next = window.repo.root
    loader.start_waiting_commit(window)
  end)
end

return M
