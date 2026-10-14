local names = require("git.flows.names")
local runner = require("git.flows.runner")
local popup = require("popup")
local M = {}

function M.idle(window)
  return not window:here().operation
end

function M.can_build_on_head(window)
  return M.idle(window) and window.refs.head.hash ~= nil
end

function M.merge(window, ref, name)
  runner.act(window, "merge", { ref = ref, current = window.refs.head.branch }, {
    doing = "Merging " .. name, failed = "The merge did not work",
    done = function(result)
      if result.previous == result.head then
        return "Nothing to merge from " .. name
      end
      return "Merged " .. name .. " into " .. names.current(window)
    end,
  })
end

local function undo_rebase(window, branch, result)
  return {
    label = "Restore",
    action = function()
      runner.perform(window, "reset", { target = result.previous, mode = "hard", current = branch, expected = result.head }, {
        question = "Bring back " .. (branch or "HEAD") .. " as it was before the rebase?", verb = "Restore",
        doing = "Restoring", failed = "Cannot bring it back",
        text = function()
          return { "The original commits come back, the rebased ones are dropped." }
        end,
        done = function()
          return "Restored " .. (branch or "HEAD") .. " at " .. result.previous:sub(1, 8)
        end,
      })
    end,
  }
end

local function rebased(window, branch, result, onto)
  return ("Rebased %s%s, it was at %s"):format(branch or "HEAD", onto, result.previous:sub(1, 8)), undo_rebase(window, branch, result)
end

function M.rebase(window, ref, name)
  local branch = window.refs.head.branch
  runner.act(window, "rebase", { onto = ref, current = branch }, {
    question = "Rebase " .. names.current(window) .. " and rewrite these commits?", verb = "Rebase",
    doing = "Rebasing onto " .. name, failed = "The rebase did not work",
    done = function(result)
      if result.previous == result.head then
        return "Nothing to rebase"
      end
      return rebased(window, branch, result, " onto " .. name)
    end,
  })
end

local function ask_about_conflicts(window, problem, paths)
  popup.dialog({
    title = "Are the conflicts resolved?", text = problem,
    buttons = { { label = "Cancel" }, {
      label = "Mark as Resolved",
      action = function()
        runner.act(window, "mark_resolved", { paths = paths }, {
          question = "Mark as resolved with the conflict markers inside?", verb = "Mark as Resolved", failed = "Cannot mark the files",
          done = function()
            return "Marked as resolved" .. (M.idle(window) and "" or ", now continue")
          end,
        })
      end,
    }, {
      label = "Open Conflicts",
      action = function()
        window:open_conflicts()
      end,
    } },
    default = 3,
  })
end

function M.mark_resolved(window)
  window:with_conflicts(function(paths)
    local text = { "Git still counts these files as conflicts:" }
    for _, path in ipairs(paths) do
      text[#text + 1] = "  " .. path
    end
    ask_about_conflicts(window, text, paths)
  end)
end

function M.continue_operation(window, included)
  local here = window:here()
  runner.act(window, "continue_operation", { included = included }, {
    doing = "Continuing", failed = "Cannot continue",
    done = function(result)
      if here.operation == "rebase" then
        return rebased(window, here.operation_branch, result, "")
      end
      return "Done, no more conflicts"
    end,
    on = {
      unresolved = function(problem, paths)
        ask_about_conflicts(window, problem, paths)
      end,
      unstaged = function(problem, paths)
        runner.offer({
          title = "Take the other changes into this commit?", text = problem, verb = "Include and Continue",
          action = function()
            M.continue_operation(window, paths)
          end,
        })
      end,
    },
  })
end

function M.abort_operation(window)
  local operation = window:here().operation
  runner.perform(window, "abort_operation", {}, {
    question = "Abort the " .. operation .. " and lose this work?", verb = "Abort", doing = "Aborting", failed = "Cannot abort",
    done = function()
      return "Aborted the " .. operation
    end,
  })
end

return M
