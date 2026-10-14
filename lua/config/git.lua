local diff_window = require("diff.window")
local git_changes = require("git.changes")
local line_history = require("diff.line_history")
local panel = require("diff.panel")
local revision_buffer = require("diff.revision_buffer")
local selection = require("editing.selection")
local split = require("diff.split")
local M = {}

local entry_format = "%C(yellow)%h%Creset %Cgreen(%><(12)%cr%><|(12))%Creset %s %C(blue)<%an>%Creset"
local log_command = 'git log --color --pretty=format:"' .. entry_format .. '"'

function M.buffer_file(buf)
  buf = vim.b[buf].markdown_source or buf
  local name = vim.api.nvim_buf_get_name(buf)
  local side = revision_buffer.parse(name)
  if side then
    return vim.fs.joinpath(vim.b[buf].repo_root, side.path)
  end
  if name ~= "" and vim.bo[buf].buftype == "" then
    return vim.fn.fnamemodify(name, ":p")
  end
end

function M.selected_source_lines()
  local first, last = selection.lines()
  local preview = require("markdown.preview")
  return preview.source_line(0, first), preview.source_line(0, last)
end

function M.leave_visual_mode()
  if selection.is_active() then
    vim.cmd("normal! \27")
  end
end

local function current_repo()
  local status = vim.b.git_status
  local known = vim.b.repo_root or status and status.root
  if known then
    return known
  end
  local name = vim.api.nvim_buf_get_name(0)
  return vim.bo.buftype == "" and name ~= "" and vim.fs.root(name, ".git") or vim.fn.getcwd()
end

function M.run(...)
  local lines = vim.fn.systemlist({ "git", "-C", current_repo(), ... })
  return lines, vim.v.shell_error == 0
end

function M.commit_exists(revision)
  local _, found = M.run("rev-parse", "--verify", "--quiet", revision .. "^{commit}")
  return found
end

local function created_from(branch)
  local reflog = M.run("reflog", "show", "--format=%gs", "refs/heads/" .. branch)
  local start = (reflog[#reflog] or ""):match("^branch: Created from (.+)$")
  return start ~= "HEAD" and start or nil
end

function M.parent_branch()
  local candidates = { "main", "master", "origin/main", "origin/master" }
  local branch = M.run("branch", "--show-current")[1] or ""
  local start = branch ~= "" and created_from(branch)
  if start then
    table.insert(candidates, 1, start)
  end
  local parent = vim.iter(candidates):find(M.commit_exists)
  if not parent then
    vim.notify("No main/master branch found", vim.log.levels.ERROR)
  end
  return parent
end

local function selected_hash(selected)
  return selected[1] and selected[1]:match("^%x+")
end

local copy_hash = {
  fn = function(selected)
    local hash = selected_hash(selected)
    if hash then
      vim.fn.setreg("+", hash)
      vim.notify("Copied " .. hash)
    end
  end,
  exec_silent = true,
  header = "Copy Commit Hash",
  desc = "copy-commit-hash",
}

function M.history(range, path)
  local scope = path and " -- " .. vim.fn.shellescape(path) or ""
  require("fzf-lua").git_commits({
    cwd = current_repo(),
    cmd = log_command .. (range and " " .. range or "") .. scope,
    preview = "git show --color {1}" .. scope,
    actions = {
      ["ctrl-d"] = false,
      ["ctrl-y"] = copy_hash,
      enter = {
        fn = function(selected)
          local hash = selected_hash(selected)
          if hash then
            panel.open({ revision = hash, commit = true, paths = path and { path } })
          end
        end,
        desc = "open-commit",
      },
    },
  })
end

local function open_at_line(repo, commit)
  local paths = vim.tbl_map(function(path)
    return ":(top,literal)" .. path
  end, { commit.path, commit.old_path })
  local request = { revision = commit.hash, commit = true, paths = paths, cwd = repo.toplevel }
  panel.open(request, { first_file = commit.path, folder = repo.toplevel }, function(opened)
    if opened and commit.lnum and panel.find() == opened and vim.api.nvim_get_current_buf() ~= opened then
      diff_window.jump(commit.lnum)
      vim.cmd("normal! ^zz")
      split.sync()
    end
  end)
end

local function pick_line_commit(place)
  local commits, process = {}, nil
  local function load(add)
    process = line_history.read(place, entry_format, function(commit)
      commits[commit.hash] = commit
      add(commit.entry)
    end, function(problem)
      add(nil)
      if problem then
        vim.notify(problem, vim.log.levels.ERROR)
      end
    end)
  end
  local function show(selected)
    return (commits[selected_hash(selected)] or {}).text or ""
  end
  local function stop()
    if process and not process:is_closing() then
      process:kill("sigterm")
    end
  end
  require("fzf-lua").git_commits({
    cwd = place.repo.toplevel,
    cmd = load,
    preview = require("fzf-lua.shell").stringify_data(show, {}, "{}"),
    winopts = { on_close = stop },
    actions = {
      ["ctrl-d"] = false,
      ["ctrl-y"] = copy_hash,
      enter = {
        fn = function(selected)
          local commit = commits[selected_hash(selected)]
          if commit then
            open_at_line(place.repo, commit)
          end
        end,
        desc = "open-commit",
      },
    },
  })
end

function M.line_history(buf, first, last)
  local win = vim.api.nvim_get_current_win()
  git_changes.start(function()
    local place, problem = line_history.locate(buf, first, last)
    if not place then
      vim.notify(problem, vim.log.levels.WARN)
    elseif vim.api.nvim_get_current_win() == win then
      pick_line_commit(place)
    end
  end)
end

function M.review(revision, title)
  panel.open({ revision = revision }, { title = title })
end

local function explore(directory)
  Snacks.explorer({ cwd = directory })
end

local function open_window_review(opts, opened)
  local request = { revision = opts.commit or opts.revision, commit = opts.commit ~= nil }
  panel.open(request, { first_file = opts.file, title = opts.title }, opened)
end

function M.window()
  local window = require("git.window")
  window.explore = explore
  window.open_review = open_window_review
  return window
end

return M
