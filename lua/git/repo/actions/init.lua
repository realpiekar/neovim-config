local fail = require("git.repo.task").fail
local names = require("git.repo.names")
local refs = require("git.repo.refs")
local worktree_list = require("git.repo.worktrees")
local push_target = require("git.repo.push_target")
local losses = require("git.repo.losses")
local checkout = require("git.repo.actions.checkout")
local branches = require("git.repo.actions.branches")
local tags = require("git.repo.actions.tags")
local worktrees = require("git.repo.actions.worktrees")
local commit = require("git.repo.actions.commit")
local rewrite = require("git.repo.actions.rewrite")
local history = require("git.repo.actions.history")
local operation = require("git.repo.actions.operation")
local sync = require("git.repo.actions.sync")
local stash = require("git.repo.actions.stash")
local M = {}

M.kinds = {
  checkout = checkout.checkout,
  smart_checkout = checkout.smart_checkout,
  create_branch = branches.create,
  rename_branch = branches.rename,
  delete_branch = branches.delete,
  create_tag = tags.create,
  delete_tag = tags.delete,
  worktree_add = worktrees.add,
  worktree_remove = worktrees.remove,
  worktree_lock = worktrees.lock,
  worktree_unlock = worktrees.unlock,
  worktree_prune = worktrees.prune,
  commit_files = commit.create,
  undo_commit = commit.undo,
  rewrite = rewrite.rewrite,
  undo_rewrite = rewrite.undo,
  merge = history.merge,
  rebase = history.rebase,
  cherry_pick = history.cherry_pick,
  revert = history.revert,
  reset = history.reset,
  mark_resolved = operation.mark_resolved,
  continue_operation = operation.continue,
  abort_operation = operation.abort,
  fetch = sync.fetch,
  pull = sync.pull,
  push = sync.push,
  delete_remote_branch = sync.delete_remote_branch,
  stash_push = stash.push,
  stash_apply = stash.apply,
  stash_pop = stash.pop,
  stash_drop = stash.drop,
}

local network_only = { fetch = true, push = true, delete_remote_branch = true }

local deleted_ref = {
  delete_branch = "refs/heads/",
  delete_tag = "refs/tags/",
  delete_remote_branch = "refs/remotes/",
}

local function subject_of(repo, kind, args)
  if kind == "push" then
    return "The remote branch", not args.tag and push_target.find(repo, args).expected or nil
  elseif kind == "worktree_remove" then
    return "This worktree", worktree_list.find(repo, args.path).hash
  elseif kind == "commit_files" or kind == "undo_commit" then
    local tree = worktree_list.find(repo, args.path)
    return tree.branch or vim.fs.basename(tree.path), tree.hash
  elseif deleted_ref[kind] then
    return args.name, refs.existing(repo, deleted_ref[kind] .. names.plain(args.name, "name"))
  end
  local own = ({ rename_branch = args.name, rewrite = args.branch, undo_rewrite = args.branch })[kind]
  local revision = own and names.branch_ref(own) or "HEAD"
  return names.short(revision), refs.hash_of(repo, revision)
end

local function refuse_moved(repo, kind, args)
  local name, hash = subject_of(repo, kind, args)
  if args.expected and args.expected ~= hash then
    fail(name .. " has moved since you looked at it.", "changed")
  elseif args.current and refs.head(repo).branch ~= args.current then
    fail(args.current .. " is not the current branch any more.", "changed")
  end
  return hash
end

local function refuse_unasked_losses(repo, kind, args)
  local lines = losses.of(repo, kind, args)
  if #lines == 0 then
    return false
  elseif not args.accepted then
    fail("This would lose work.\n" .. table.concat(lines, "\n"), "losses", lines)
  elseif args.accepted.token ~= lines.token then
    fail("Something changed since you were asked.\n" .. table.concat(lines, "\n"), "losses", lines)
  end
  return true
end

local function perform(repo, kind, args)
  local expected = refuse_moved(repo, kind, args)
  if kind == "worktree_remove" then
    worktrees.removable(repo, args.path)
  end
  local loses = refuse_unasked_losses(repo, kind, args)
  args = vim.tbl_extend("force", args, { expected = expected })
  if network_only[kind] then
    return M.kinds[kind](repo, args, loses)
  end
  local previous = refs.hash_of(repo, "HEAD")
  local result = M.kinds[kind](repo, args, loses)
  result.previous, result.head = result.previous or previous, refs.hash_of(repo, "HEAD")
  return result
end

function M.run(repo, kind, args)
  if network_only[kind] then
    return perform(repo, kind, args)
  elseif repo.busy then
    fail("Git is still busy with another action: " .. repo.busy:gsub("_", " ") .. ".", "busy")
  end
  repo.busy = kind
  local ok, result = pcall(perform, repo, kind, args)
  repo.busy = nil
  if not ok then
    error(result, 0)
  end
  return result
end

return M
