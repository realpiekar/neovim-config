local flows = require("git.flows")

local function current_branch(window)
  return flows.branch_named(window, window.refs.head.branch)
end

return {
  fetch = {
    label = "Fetch", busy = "Fetching", key = "f", icon = "\u{f019}",
    enabled = function(window)
      return #window.refs.remote_names > 0
    end,
    run = flows.fetch,
  },
  pull = {
    label = "Pull", busy = "Pulling", key = "l", icon = "\u{f063}",
    enabled = function(window)
      local branch = current_branch(window)
      return branch and branch.upstream and not branch.gone and flows.idle(window)
    end,
    run = function(window)
      flows.pull(window, current_branch(window))
    end,
  },
  push = {
    label = "Push…", tool = "Push", busy = "Pushing", key = "p", icon = "\u{f062}",
    enabled = function(window)
      return window.refs.head.branch and window.refs.head.hash and #window.refs.remote_names > 0
    end,
    run = function(window)
      flows.push(window, { branch = window.refs.head.branch })
    end,
  },
  new_branch_here = {
    label = "New Branch…", tool = "Branch", key = "n", icon = "\u{f067}", enabled = flows.can_build_on_head,
    run = function(window)
      flows.new_branch(window, "HEAD", flows.current(window))
    end,
  },
  new_worktree_here = {
    label = "New Worktree…", tool = "Worktree", key = "w", icon = "\u{f067}",
    enabled = function(window)
      return window.refs.head.hash ~= nil
    end,
    run = function(window)
      local head = window.refs.head
      flows.new_worktree(window, { kind = head.branch and "branch" or "commit", item = current_branch(window) or head })
    end,
  },
  stash_changes = {
    label = "Stash Changes…", key = "s",
    shown = function(_, target)
      return target.kind ~= "changes" or target.item.current
    end,
    enabled = function(window)
      local changes = window:here().changes
      return changes and changes.total > 0 and flows.idle(window)
    end,
    run = flows.stash_changes,
  },
}
