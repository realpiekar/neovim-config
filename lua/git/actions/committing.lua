local flows = require("git.flows")

local function has_files_here(window)
  return window:files_here() ~= nil
end

local function can_commit(window)
  return window:committing() ~= nil and not window.running.commit_files
end

return {
  commit_files = {
    label = "Commit…", tool = "Commit", busy = "Committing", key = "c", icon = "\u{f417}", direct = { "c" },
    help = "Commit: choose the files and write the message",
    shown = function(window, target)
      return target.kind ~= "repository" or flows.idle(window)
    end,
    enabled = function(window, target)
      local place = window:commit_place(target)
      return place.changes and place.changes.total > 0 and not place.operation
    end,
    can_wait = function(window, target)
      return window.reading_worktrees ~= nil and not window:commit_place(target).operation
    end,
    refused = function(window, target)
      local place = window:commit_place(target)
      if place.operation then
        return "Finish the " .. place.operation .. " in " .. place.name .. " first"
      elseif not place.changes and not place.bare then
        return "Cannot read the changes in " .. place.name
      end
      return "No changes to commit in " .. place.name
    end,
    run = function(window, target)
      window:open_commit(window:commit_place(target))
    end,
  },
  toggle_file = {
    label = function(window)
      return window:check_state(window:files_here()) == "on" and "Leave Out of the Commit" or "Include in the Commit"
    end,
    key = "x", direct = { "x" }, help = "Commit: check or uncheck the selected file or folder",
    shown = has_files_here, enabled = has_files_here,
    run = function(window)
      window:toggle_files(window:files_here())
    end,
  },
  amend = {
    label = "Amend", direct = { "A" }, help = "Commit: Amend, change the last commit instead of making a new one",
    enabled = function(window)
      return can_commit(window) and window:committing().hash ~= nil
    end,
    run = function(window)
      window:toggle_amend()
    end,
  },
  commit_now = {
    label = "Commit", enabled = can_commit,
    run = function(window)
      window:submit_commit(false)
    end,
  },
  commit_and_push = {
    label = "Commit and Push…", enabled = can_commit,
    run = function(window)
      window:submit_commit(true)
    end,
  },
}
