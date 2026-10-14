local flows = require("git.flows")
local popup = require("popup")
local words = require("text")

local function go_to_one_of(window, relatives, kind, title)
  if #relatives < 2 then
    return window:go_to_entry(relatives[1], kind)
  end
  local items = {}
  for index, entry in ipairs(relatives) do
    items[index] = {
      label = entry.uncommitted and entry.subject or entry.hash:sub(1, 8) .. "  " .. words.fit(entry.subject, 60),
      action = function()
        window:go_to_entry(entry, kind)
      end,
    }
  end
  popup.menu(items, { at = window.menu_at, title = title })
end

return {
  show_diff = {
    label = "Show Diff", key = "d",
    run = function(window, target)
      window:review({ commit = target.item.hash })
    end,
  },
  cherry_pick = { label = "Cherry-Pick", key = "p", enabled = flows.idle, run = flows.cherry_pick },
  revert = { label = "Revert", key = "r", enabled = flows.idle, run = flows.revert },
  edit_message = { label = "Edit Message…", key = "e", enabled = flows.idle, run = flows.edit_message },
  squash = { label = "Squash Commits…", key = "s", enabled = flows.idle, run = flows.squash },
  squash_into_parent = {
    label = "Squash into Parent…", key = "s",
    enabled = function(window, target)
      return flows.idle(window) and #target.item.parents == 1
    end,
    run = flows.squash,
  },
  checkout_revision = {
    label = "Checkout Revision {target}", key = "c", enabled = flows.idle,
    run = function(window, target)
      flows.checkout(window, target.item.hash, flows.name_of(target))
    end,
  },
  reset = { label = "Reset {current} to Here…", key = "R", enabled = flows.idle, run = flows.reset },
  new_branch_from_commit = {
    label = "New Branch…", key = "n", enabled = flows.idle,
    run = function(window, target)
      flows.new_branch(window, target.item.hash, flows.name_of(target))
    end,
  },
  new_tag = { label = "New Tag…", key = "T", run = flows.new_tag },
  new_worktree_from_commit = { label = "New Worktree…", key = "w", run = flows.new_worktree },
  go_to_child = {
    label = "Go to Child", key = "h",
    enabled = function(window, target)
      return #window:children(target.item) > 0
    end,
    run = function(window, target)
      go_to_one_of(window, window:children(target.item), "child", "Children")
    end,
  },
  go_to_parent = {
    label = "Go to Parent", key = "l",
    enabled = function(window, target)
      return #window:parents(target.item) > 0
    end,
    run = function(window, target)
      go_to_one_of(window, window:parents(target.item), "parent", "Parents")
    end,
  },
  compare_versions = {
    label = "Compare Versions", key = "v",
    run = function(window, target)
      window:review_range(target.items[#target.items].hash, target.items[1].hash)
    end,
  },
}
