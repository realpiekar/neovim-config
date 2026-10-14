local flows = require("git.flows")

local function is_other(window, target)
  return target.kind ~= "branch" or target.item.name ~= window.refs.head.branch
end

local function is_elsewhere(window, target)
  return target.kind == "branch" and target.item.worktree and is_other(window, target)
end

local function can_combine(window, target)
  return flows.can_build_on_head(window) and is_other(window, target)
end

return {
  checkout = {
    label = "Checkout", key = "c",
    shown = function(window, target)
      return not is_elsewhere(window, target)
    end,
    enabled = function(window, target)
      return flows.idle(window) and is_other(window, target)
    end,
    run = function(window, target)
      flows.checkout(window, flows.revision_of(target), flows.name_of(target))
    end,
  },
  open_branch_worktree = {
    label = "Open Worktree", key = "o", shown = is_elsewhere,
    run = function(window, target)
      window:open_worktree(target.item.worktree)
    end,
  },
  only_branch = {
    key = "f",
    label = function(window, target)
      local shown = window.filter.branch and window.filter.branch.ref == target.item.ref
      return shown and "Show All Commits" or "Show Only This " .. (target.kind == "tag" and "Tag" or "Branch")
    end,
    run = function(window, target)
      window:toggle_branch_filter(target.item)
    end,
  },
  new_branch = {
    label = "New Branch from {target}…", key = "n", enabled = flows.idle,
    run = function(window, target)
      flows.new_branch(window, flows.revision_of(target), flows.name_of(target))
    end,
  },
  new_worktree = { label = "New Worktree from {target}…", key = "w", run = flows.new_worktree },
  diff_with_files = {
    label = "Show Diff with Working Tree", key = "t",
    run = function(window, target)
      window:review({ revision = target.item.hash:sub(1, 10) })
    end,
  },
  compare = {
    label = "Compare with {current}", key = "v", shown = is_other,
    enabled = function(window, target)
      return target.item.hash ~= window.refs.head.hash
    end,
    run = function(window, target)
      window:compare(window.refs.head.hash, target.item.hash, flows.name_of(target) .. " vs " .. flows.current(window))
    end,
  },
  rebase = {
    label = "Rebase {current} onto {target}", key = "b", shown = is_other, enabled = can_combine,
    run = function(window, target)
      flows.rebase(window, flows.revision_of(target), flows.name_of(target))
    end,
  },
  merge = {
    label = "Merge {target} into {current}", key = "m", shown = is_other, enabled = can_combine,
    run = function(window, target)
      flows.merge(window, flows.revision_of(target), flows.name_of(target))
    end,
  },
  update = {
    label = "Update", key = "u",
    enabled = function(_, target)
      return target.item.upstream and not target.item.gone
    end,
    run = function(window, target)
      flows.pull(window, target.item)
    end,
  },
  push_branch = {
    label = "Push…", key = "p",
    enabled = function(window)
      return #window.refs.remote_names > 0
    end,
    run = function(window, target)
      if target.kind == "tag" then
        flows.push_tag(window, target.item)
      else
        flows.push(window, { branch = target.item.name })
      end
    end,
  },
  rename = {
    label = "Rename…", key = "r",
    run = function(window, target)
      flows.rename_branch(window, target.item)
    end,
  },
  delete = {
    label = "Delete", key = "D",
    enabled = function(_, target)
      return target.kind == "tag" or not target.item.worktree
    end,
    run = function(window, target)
      local delete = target.kind == "tag" and flows.delete_tag or flows.delete_branch
      delete(window, target.item)
    end,
  },
  delete_on_remote = {
    label = "Delete on Remote…", key = "D",
    run = function(window, target)
      flows.delete_on_remote(window, target.item)
    end,
  },
}
