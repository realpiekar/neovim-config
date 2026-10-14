local flows = require("git.flows")

return {
  open_worktree = {
    label = "Open", key = "o",
    enabled = function(_, target)
      return not target.item.missing and not target.item.bare
    end,
    run = function(window, target)
      window:open_worktree(target.item.path)
    end,
  },
  show_changes = {
    label = "Show Changes", key = "d",
    enabled = function(_, target)
      return target.item.changes and target.item.changes.total > 0
    end,
    run = function(window, target)
      window:review({ dir = target.item.path })
    end,
  },
  compare_worktree = {
    label = "Compare with {main}", key = "v",
    enabled = function(window, target)
      return target.item.hash and window:main_hash() and (target.item.ahead or 0) > 0
    end,
    run = function(window, target)
      window:compare(window:main_hash(), target.item.hash, target.item.name .. " vs " .. (window.refs.main or "main"))
    end,
  },
  merge_worktree = {
    label = "Merge {branch} into {current}", key = "m",
    enabled = function(window, target)
      return target.item.hash and not target.item.current and flows.can_build_on_head(window)
    end,
    run = function(window, target)
      flows.merge(window, flows.revision_of(target), target.item.branch or target.item.hash:sub(1, 8))
    end,
  },
  lock = {
    label = "Lock…", key = "l",
    shown = function(_, target)
      return not target.item.locked
    end,
    enabled = function(_, target)
      return not target.item.main
    end,
    run = function(window, target)
      flows.lock_worktree(window, target.item)
    end,
  },
  unlock = {
    label = "Unlock", key = "l",
    shown = function(_, target)
      return target.item.locked
    end,
    run = function(window, target)
      flows.unlock_worktree(window, target.item)
    end,
  },
  remove_worktree = {
    label = "Remove…", key = "D",
    enabled = function(_, target)
      local tree = target.item
      return not tree.main and not tree.current and not tree.locked and not tree.missing
    end,
    run = function(window, target)
      flows.remove_worktree(window, target.item)
    end,
  },
  prune = {
    label = "Prune Missing", key = "x",
    enabled = function(window)
      return vim.iter(window.worktrees):any(function(tree)
        return tree.missing and not tree.locked
      end)
    end,
    run = flows.prune_worktrees,
  },
}
