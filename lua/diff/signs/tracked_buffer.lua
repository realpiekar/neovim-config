local api, uv = vim.api, vim.uv
local big_files = require("big_files")
local git = require("git.changes")
local comparison = require("diff.signs.comparison")
local file_text = require("diff.signs.file_text")
local marks = require("diff.signs.marks")
local moved_file = require("diff.signs.moved_file")
local repo_watcher = require("git.repo_watcher")
local M = {}

local max_lines = 40000
local states, reported = {}, {}

local function hide(buf)
  if api.nvim_buf_is_valid(buf) then
    marks.clear(buf)
    vim.b[buf].git_status = nil
  end
end

function M.detach(buf, keep_signs)
  local state = states[buf]
  states[buf] = nil
  if not keep_signs then
    hide(buf)
  end
  if not state then
    return
  end
  state.timer:close()
  local gitdir = state.repo and state.repo.gitdir
  for _, other in pairs(states) do
    if other.repo and other.repo.gitdir == gitdir then
      return
    end
  end
  repo_watcher.unwatch(gitdir, "signs")
end

function M.run(state, job)
  table.insert(state.jobs, job)
  if #state.jobs > 1 then
    return
  end
  git.start(function()
    while state.jobs[1] do
      local ok, message = pcall(state.jobs[1])
      table.remove(state.jobs, 1)
      if not ok then
        vim.notify(message, vim.log.levels.ERROR)
      end
    end
  end)
end

local function quietly(job)
  return function()
    local ok, problem = pcall(job)
    problem = not ok and problem:match("[^\n]*$")
    if problem and not reported[problem] then
      reported[problem] = true
      vim.notify(require("text").fit(problem, vim.o.columns - 12), vim.log.levels.WARN)
    end
  end
end

local function alive(state)
  if states[state.buf] == state and not api.nvim_buf_is_loaded(state.buf) then
    M.detach(state.buf)
  end
  return states[state.buf] == state
end

local function visible(state)
  state.stale = #vim.fn.win_findbuf(state.buf) == 0
  return not state.stale
end

local function load(state)
  if not alive(state) then
    return false
  end
  local repo = state.repo
  local present = uv.fs_stat(repo.toplevel) and uv.fs_stat(repo.gitdir)
  local index = present and git.index_text(repo, state.path)
  local head = index and git.head_text(repo, state.path)
  local moved = present and not index and state.index and moved_file.find(state.buf, repo, state.path)
  if not alive(state) then
    return false
  elseif not present then
    M.detach(state.buf)
    return false
  elseif not index then
    state.index, state.unstaged = nil, nil
    hide(state.buf)
    if moved and uv.fs_stat(moved) and vim.fn.bufexists(moved) == 0 then
      moved_file.follow(state.buf, moved)
    end
    return false
  end
  state.index, state.head = file_text.parse_both(index.text, head or "", file_text.format_of(state.buf))
  state.index_entry, state.staged = index.entry, nil
  vim.b[state.buf].git_status = { root = repo.toplevel, gitdir = repo.gitdir }
  return true
end

function M.compute(state)
  state.buffer = file_text.read_buffer(state.buf, state.index)
  state.unstaged = comparison.compare(state.index, state.buffer)
  state.staged = state.staged or comparison.compare(state.head, state.index)
  marks.place(state)
end

function M.reload(state)
  local loaded = load(state)
  if loaded then
    M.compute(state)
  end
  return loaded
end

local function refresh(state)
  if state.queued or not visible(state) then
    return
  end
  state.queued = true
  M.run(state, quietly(function()
    state.queued = false
    M.reload(state)
  end))
end

local function update(state)
  if state.outdated and not vim.bo[state.buf].modified then
    state.outdated = false
    refresh(state)
  elseif state.index and visible(state) then
    M.compute(state)
  end
end

local function refresh_repo(gitdir)
  for _, state in pairs(states) do
    if state.repo and state.repo.gitdir == gitdir then
      refresh(state)
    end
  end
end

local function follow_edits(state)
  local update_soon = vim.schedule_wrap(function()
    if alive(state) then
      update(state)
    end
  end)
  api.nvim_buf_attach(state.buf, false, {
    on_lines = function(_, buf, _, first, _, last)
      if states[buf] ~= state then
        return true
      end
      if last > first then
        marks.keep_edited(buf, first, last - 1)
      end
      state.timer:start(100, 0, update_soon)
    end,
    on_reload = function(_, buf)
      if states[buf] == state then
        refresh(state)
      end
    end,
    on_detach = function(_, buf)
      if states[buf] == state then
        M.detach(buf, true)
      end
    end,
  })
end

local function attach(buf)
  local path = uv.fs_realpath(api.nvim_buf_get_name(buf))
  local is_file = vim.bo[buf].buftype == "" and path and uv.fs_stat(path).type == "file"
  if not is_file or big_files.is_big(buf) or api.nvim_buf_line_count(buf) > max_lines then
    return M.detach(buf)
  end
  local state = { buf = buf, jobs = {}, timer = uv.new_timer() }
  states[buf] = state
  M.run(state, quietly(function()
    local repo = git.repo(vim.fs.dirname(path))
    local relative = repo and vim.fs.relpath(repo.toplevel, path)
    local ignored = repo and git.git(repo.toplevel, { "check-attr", "-z", "diff", "--", relative }):find("%zunset%z$")
    if not alive(state) then
      return
    elseif not repo or ignored then
      return M.detach(buf)
    end
    state.repo, state.path = repo, relative
    repo_watcher.watch(repo, "signs", refresh_repo)
    follow_edits(state)
    M.reload(state)
  end))
end

function M.attach_soon(buf)
  vim.schedule(function()
    if not api.nvim_buf_is_loaded(buf) or #vim.fn.win_findbuf(buf) == 0 then
      return
    elseif not states[buf] or big_files.is_big(buf) then
      attach(buf)
    elseif states[buf].stale then
      refresh(states[buf])
    end
  end)
end

function M.update(buf)
  if states[buf] then
    update(states[buf])
  end
end

function M.update_options(buf)
  if states[buf] then
    states[buf].outdated = true
    update(states[buf])
  end
end

function M.compare_again()
  for _, state in pairs(states) do
    state.staged = nil
    update(state)
  end
end

function M.current()
  local state = states[api.nvim_get_current_buf()]
  return state and state.unstaged and state
end

return M
