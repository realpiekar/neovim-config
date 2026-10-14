local flows = require("git.flows")

local function is_busy(window)
  return not flows.idle(window)
end

local function can_continue(window)
  return is_busy(window) and window:here().operation ~= "bisect"
end

local function has_conflicts(window)
  local changes = window:here().changes
  return changes and changes.conflicts > 0
end

local function can_mark(window)
  return has_conflicts(window) and flows.idle(window)
end

return {
  continue_operation = {
    label = "Continue", key = "c", shown = can_continue, enabled = can_continue,
    run = function(window)
      flows.continue_operation(window)
    end,
  },
  abort_operation = { label = "Abort", key = "a", shown = is_busy, enabled = is_busy, run = flows.abort_operation },
  open_conflicts = {
    label = "Open Conflicts", key = "o", shown = has_conflicts, enabled = has_conflicts,
    run = function(window)
      window:open_conflicts()
    end,
  },
  mark_resolved = { label = "Mark as Resolved", key = "v", shown = can_mark, enabled = can_mark, run = flows.mark_resolved },
}
