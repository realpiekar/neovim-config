local api, uv = vim.api, vim.uv
local actions = require("git.actions")
local filters = require("git.filters")
local log = require("git.log")
local log_view = require("git.window.log_view")
local navigation = require("git.window.navigation")
local shown = require("git.window.shown")
local status = require("git.window.status")
local view = require("git.window.view")
local words = require("text")
local selection = require("editing.selection")
local M = {}

local page = 20000
local early_commits = 400

function M.stop(window)
  for _, handle in ipairs(window.loading and window.loading.handles or {}) do
    handle.stop()
  end
  window.loading = nil
end

local function no_answer(window, problem)
  local root, main = window.repo.root, window.repo.main_root
  if uv.fs_stat(root) then
    return status.say(window, "Git did not answer: " .. words.clean(problem:match("^[^\n]*")))
  end
  status.say(window, "The folder " .. vim.fs.basename(root) .. " was removed", main ~= root and {
    label = "Go to " .. vim.fs.basename(main),
    action = function()
      window:close()
      window.open_window(main)
    end,
  } or nil)
end

local function failed(window, load, problem)
  if load == window.loading then
    M.stop(window)
    status.finish(window, "more")
    no_answer(window, problem)
  end
end

local function has_focus(window)
  return api.nvim_get_current_tabpage() == window.tab and api.nvim_win_get_config(0).relative == ""
end

function M.start_waiting_commit(window)
  if not window.commit_next or not window.picture or window.loading or window.reading_worktrees then
    return
  end
  for _, place in ipairs(window.worktrees) do
    if place.path == window.commit_next then
      window.commit_next = nil
      if has_focus(window) then
        actions.run("commit_files", window, { kind = "worktree", item = place })
      end
      return
    end
  end
end

local function worktrees_changed(window)
  view.render_tree(window)
  view.render_banner(window)
  if window.data and not window.loading then
    window.data.worktrees = window.worktrees
    log_view.draw(window, window.data, function()
      window.opened = true
      shown.refresh(window)
      M.start_waiting_commit(window)
    end)
  end
end

local function take(window, data)
  window.refs = data.refs
  window.data = data
  window.all_commits = next(data.filter) and window.all_commits or data.commits
  view.render_tree(window)
  view.render_bars(window)
end

local function complete(window, load, data)
  if load.finishing or load.painted == false then
    return
  end
  load.finishing = true
  log_view.draw(window, data, function()
    window.signature = load.signature
    window.loading = nil
    window.opened = window.opened or next(data.worktrees) ~= nil
    status.finish(window, "more")
    take(window, data)
    shown.refresh(window)
    if data.worktrees ~= window.worktrees then
      return worktrees_changed(window)
    end
    M.start_waiting_commit(window)
  end)
end

local function advance(window, load)
  if load ~= window.loading or not load.refs or not (load.waited or not window.reading_worktrees) then
    return
  end
  if load.problem and (load.refs.head.hash or #load.refs.locals > 0) then
    return failed(window, load, load.problem)
  end
  local data = { refs = load.refs, worktrees = window.worktrees, filter = load.filter, commits = load.commits }
  if load.result then
    data.more = load.result.more
    complete(window, load, data)
  elseif load.early and load.painted == nil and #load.commits >= vim.o.lines then
    load.painted = false
    data.commits = vim.list_slice(load.commits, 1, early_commits)
    take(window, data)
    log_view.draw(window, data, function()
      load.painted = true
      advance(window, load)
    end)
  end
end

local function take_worktrees(window, worktrees, problem)
  if worktrees and not vim.deep_equal(worktrees, window.worktrees) then
    window.worktrees = worktrees
    worktrees_changed(window)
  elseif window.loading then
    return
  elseif problem then
    no_answer(window, problem)
  else
    if window.shown and window.shown.kind == "changes" then
      shown.refresh(window)
    end
    M.start_waiting_commit(window)
  end
end

local function read_worktrees(window)
  if window.reading_worktrees then
    window.reading_worktrees.stop()
  end
  local started = uv.now()
  window.reading_worktrees = window.repo:worktrees(function(worktrees, problem)
    window.reading_worktrees = nil
    if not window:alive() then
      return
    end
    window.next_worktrees = uv.now() + math.max(window.tick_ms - 500, 20 * (uv.now() - started))
    take_worktrees(window, worktrees, problem)
    if window.loading then
      advance(window, window.loading)
    end
  end)
end

local function lost_filter(window, refs)
  local branch = window.filter.branch
  if not branch or not vim.startswith(branch.ref, "refs/") then
    return false
  end
  for _, group in ipairs({ refs.locals, refs.remotes, refs.tags }) do
    for _, entry in ipairs(group) do
      if entry.ref == branch.ref then
        return false
      end
    end
  end
  return true
end

local function read_signature(window, load)
  return window.repo:signature(function(signature)
    load.signature = signature
  end)
end

local function read_refs(window, load)
  return window.repo:refs(function(refs, problem)
    if problem then
      return failed(window, load, problem)
    elseif lost_filter(window, refs) then
      return M.set_filter(window, "branch", nil)
    end
    load.refs = refs
    advance(window, load)
  end)
end

local function read_commits(window, load)
  local query = filters.for_log(load.filter)
  query.limit = window.limit
  return window.repo:log(query, function(commits)
    vim.list_extend(load.commits, commits)
    advance(window, load)
  end, function(result, problem)
    load.result = result or { more = false }
    load.problem = problem
    advance(window, load)
  end)
end

function M.load(window, early)
  if window.loading then
    log_view.cancel(window)
  end
  M.stop(window)
  window.limit = window.limit or page
  local load = { commits = {}, early = early, handles = {}, filter = window.filter }
  window.loading = load
  for _, read in ipairs({ read_signature, read_refs, read_commits }) do
    table.insert(load.handles, read(window, load))
  end
  read_worktrees(window)
  window:later("patience", early and 130 or 400, function()
    load.waited = true
    advance(window, load)
  end)
  view.render_bars(window)
end

function M.refresh(window)
  M.load(window, false)
end

function M.load_more(window)
  window.limit = window.limit + page
  status.begin(window, "more", "Loading more commits")
  M.load(window, false)
end

local function is_idle(window)
  return has_focus(window) and not window.loading and not selection.is_active() and not next(window.running)
end

function M.tick(window)
  if not is_idle(window) then
    return
  end
  if window.picture and window.picture.today ~= log.midnight() then
    return M.refresh(window)
  end
  if not window.reading_worktrees and uv.now() >= window.next_worktrees then
    read_worktrees(window)
  end
  if window.checking then
    return
  end
  window.checking = true
  window.repo:signature(function(signature)
    window.checking = false
    if window:alive() and signature and signature ~= window.signature and is_idle(window) then
      M.refresh(window)
    end
  end)
end

local function apply_filter(window, filter)
  window.filter = filter
  window.limit = nil
  view.render_tree(window)
  M.load(window, true)
end

function M.set_filter(window, name, value)
  local filter = vim.tbl_extend("force", {}, window.filter)
  filter[name] = value
  apply_filter(window, filter)
end

function M.clear_filters(window)
  apply_filter(window, {})
end

function M.toggle_branch_filter(window, branch)
  local current = window.filter.branch
  local same = current and current.ref == branch.ref
  M.set_filter(window, "branch", not same and branch or nil)
end

function M.show_hash(window, hash)
  local row = window.picture and window.picture.row_of[hash]
  if row then
    api.nvim_set_current_win(window.log.win)
    return navigation.go_to_row(window, row)
  end
  window.jump = hash
  window.filter = { branch = { name = hash:sub(1, 8), ref = hash } }
  M.load(window, true)
end

return M
