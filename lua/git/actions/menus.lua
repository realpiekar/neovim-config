local M = {}

local by_kind = {
  repository = {
    "continue_operation", "abort_operation", "open_conflicts", "mark_resolved", "-", "commit_files", "-",
    "refresh", "fetch", "pull", "push", "-", "new_branch_here", "new_worktree_here", "stash_changes", "-", "close",
  },
  branch = {
    "checkout", "open_branch_worktree", "only_branch", "-", "new_branch", "new_worktree", "-", "diff_with_files", "compare", "-",
    "rebase", "merge", "-", "update", "push_branch", "-", "rename", "delete",
  },
  remote = {
    "checkout", "only_branch", "-", "new_branch", "new_worktree", "-", "diff_with_files", "compare", "-",
    "rebase", "merge", "-", "delete_on_remote",
  },
  tag = {
    "checkout", "only_branch", "-", "new_branch", "new_worktree", "-", "diff_with_files", "compare", "-", "push_branch", "delete",
  },
  commit = {
    "show_diff", "diff_with_files", "-", "copy_hash", "cherry_pick", "revert", "-", "edit_message", "squash_into_parent", "-",
    "checkout_revision", "reset", "-",
    "new_branch_from_commit", "new_tag", "new_worktree_from_commit", "-", "go_to_child", "go_to_parent",
  },
  commits = { "compare_versions", "-", "squash", "-", "copy_hash", "cherry_pick", "revert" },
  worktree = {
    "open_worktree", "show_changes", "commit_files", "-", "compare_worktree", "merge_worktree", "-",
    "new_worktree_here", "copy_path", "-", "lock", "unlock", "remove_worktree", "prune",
  },
  changes = { "commit_files", "show_changes", "open_worktree", "-", "copy_path", "stash_changes" },
  stash = { "show_stash", "-", "apply_stash", "pop_stash", "-", "drop_stash" },
  file = { "file_diff", "open_file", "path_history", "-", "toggle_file", "-", "copy_path" },
  path = { "path_history", "-", "toggle_file", "-", "copy_path" },
}

local by_section = {
  worktrees = { "new_worktree_here", "prune" },
  ["local"] = { "new_branch_here" },
  remote = { "fetch" },
  stashes = { "stash_changes" },
}

function M.for_target(target)
  return by_kind[target.kind] or by_section[target.section] or by_kind.repository
end

return M
