local commit = require("git.flows.commit")
local history = require("git.flows.history")
local merging = require("git.flows.merging")
local names = require("git.flows.names")
local references = require("git.flows.references")
local remote = require("git.flows.remote")
local rewrite = require("git.flows.rewrite")
local runner = require("git.flows.runner")
local stashes = require("git.flows.stashes")
local worktrees = require("git.flows.worktrees")

return {
  current = names.current,
  name_of = names.name_of,
  revision_of = names.revision_of,
  hashes_of = names.hashes_of,
  quoted = names.quoted,
  branch_named = names.branch_named,

  checkout = references.checkout,
  new_branch = references.new_branch,
  rename_branch = references.rename_branch,
  delete_branch = references.delete_branch,
  new_tag = references.new_tag,
  delete_tag = references.delete_tag,

  fetch = remote.fetch,
  pull = remote.pull,
  push = remote.push,
  push_tag = remote.push_tag,
  delete_on_remote = remote.delete_on_remote,

  idle = merging.idle,
  can_build_on_head = merging.can_build_on_head,
  merge = merging.merge,
  rebase = merging.rebase,
  mark_resolved = merging.mark_resolved,
  continue_operation = merging.continue_operation,
  abort_operation = merging.abort_operation,

  commit = commit.commit,
  reset = history.reset,
  cherry_pick = history.cherry_pick,
  revert = history.revert,
  squash = rewrite.squash,
  edit_message = rewrite.edit_message,

  stash_changes = runner.stash_changes,
  apply_stash = stashes.apply_stash,
  pop_stash = stashes.pop_stash,
  drop_stash = stashes.drop_stash,

  new_worktree = worktrees.new_worktree,
  remove_worktree = worktrees.remove_worktree,
  lock_worktree = worktrees.lock_worktree,
  unlock_worktree = worktrees.unlock_worktree,
  prune_worktrees = worktrees.prune_worktrees,
}
