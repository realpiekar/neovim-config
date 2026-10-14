local uv = vim.uv
local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local names = require("git.repo.names")
local files = require("git.repo.files")
local refs = require("git.repo.refs")
local worktrees = require("git.repo.worktrees")
local branches = require("git.repo.actions.branches")
local M = {}

local function source_of(repo, args)
  if args.new_branch then
    local track, from = branches.start_point(repo, args.new_branch, args.start)
    return { track, "-b", args.new_branch }, from
  elseif args.branch then
    local branch = refs.branch(repo, args.branch)
    worktrees.refuse_checked_out(branch)
    return {}, branch.name
  end
  return { "--detach" }, (refs.resolve(repo, args.start or "HEAD"))
end

function M.add(repo, args)
  local path = files.full_path(names.plain(args.path, "folder"), repo.root)
  local options, source = source_of(repo, args)
  local result = process.act(repo, vim.list_extend(vim.list_extend({ "worktree", "add" }, options), { path, source }))
  local text = process.message_of(result)
  if result.code == 0 then
    return { output = text, path = uv.fs_realpath(path) }
  end
  for _, tree in ipairs(worktrees.list(repo)) do
    if tree.path == uv.fs_realpath(path) and not tree.missing then
      return { output = text, warning = text, path = tree.path }
    end
  end
  if args.new_branch and refs.hash_of(repo, names.branch_ref(args.new_branch)) then
    process.act(repo, { "branch", "-D", args.new_branch })
  end
  fail(text)
end

function M.removable(repo, path)
  local tree = worktrees.find(repo, path)
  if tree.main then
    fail("The main worktree cannot be removed.", "main")
  elseif tree.locked then
    fail(tree.name .. " is locked" .. (tree.reason and ": " .. tree.reason or "") .. ". Unlock it first.", "locked")
  elseif tree.current then
    fail("This window works in " .. tree.name .. ". Open another worktree and remove it from there.", "current")
  end
  for _, other in ipairs(worktrees.list(repo)) do
    if vim.startswith(other.path, tree.path .. "/") then
      fail("Another worktree is inside this folder: " .. other.path, "nested")
    end
  end
  return tree
end

function M.remove(repo, args, loses)
  local tree = M.removable(repo, args.path)
  local force = loses and { "--force" } or {}
  local result = process.act(repo, vim.list_extend(vim.list_extend({ "worktree", "remove" }, force), { tree.path }))
  if result.code ~= 0 and result.stderr:find("containing submodules", 1, true) then
    result = process.act(repo, { "worktree", "remove", "--force", tree.path })
  end
  process.must(result)
  return { hash = tree.hash, branch = tree.branch }
end

function M.lock(repo, args)
  local reason = args.reason and args.reason ~= "" and { "--reason", args.reason } or {}
  local path = worktrees.find(repo, args.path).path
  process.must(process.act(repo, vim.list_extend(vim.list_extend({ "worktree", "lock" }, reason), { path })))
  return {}
end

function M.unlock(repo, args)
  process.must(process.act(repo, { "worktree", "unlock", worktrees.find(repo, args.path).path }))
  return {}
end

function M.prune(repo)
  local before, left, removed = worktrees.list(repo), {}, {}
  process.must(process.act(repo, { "worktree", "prune", "--expire=now" }))
  for _, tree in ipairs(worktrees.list(repo)) do
    left[tree.path] = true
  end
  for _, tree in ipairs(before) do
    if not left[tree.path] then
      removed[#removed + 1] = { path = tree.path, hash = tree.hash, branch = tree.branch }
    end
  end
  return { removed = removed }
end

return M
