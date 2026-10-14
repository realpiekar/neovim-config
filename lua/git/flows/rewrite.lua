local names = require("git.flows.names")
local runner = require("git.flows.runner")
local popup = require("popup")
local words = require("text")
local M = {}

local function notes_about(plan)
  local notes, keepers = {}, vim.list_slice(plan.keepers, 1, 3)
  if plan.pushed > 0 then
    notes[1] = ("%s on the server already. Sending the result will need a force push."):format(
      words.plural(plan.pushed, "commit is", "commits are"))
  end
  if #keepers > 0 then
    local hidden = #plan.keepers - #keepers
    local more = hidden > 0 and " and " .. hidden .. " more" or ""
    notes[#notes + 1] = "The old commits stay in " .. table.concat(keepers, ", ") .. more .. "."
  end
  return notes
end

local function undo_rewrite(window, plan, result)
  return {
    label = "Restore",
    action = function()
      runner.act(window, "undo_rewrite", { branch = plan.branch, target = result.previous, expected = result.tip }, {
        doing = "Restoring", failed = "Cannot bring it back",
        done = function()
          window.jump = plan.hashes[1]
          return "Restored " .. plan.branch .. " at " .. result.previous:sub(1, 8)
        end,
      })
    end,
  }
end

local function subject_of(plan, hash)
  return #plan.hashes > 1 and #plan.hashes or hash:sub(1, 8)
end

local function rewrite(window, plan, message, texts)
  runner.act(window, "rewrite", {
    branch = plan.branch, expected = plan.tip, hashes = plan.hashes, message = message, accepted = plan.lines,
  }, {
    question = texts.question, verb = texts.verb, doing = texts.doing, failed = texts.failed,
    done = function(result)
      window.draft = nil
      if result.unchanged then
        return "The message is the same as before"
      end
      window.jump = result.commit
      return (texts.done .. ", %s was at %s"):format(subject_of(plan, result.commit), plan.branch, result.previous:sub(1, 8)),
        undo_rewrite(window, plan, result)
    end,
  })
end

local function edit(window, plan, texts)
  local key = table.concat(plan.hashes, " ")
  local draft = window.draft and window.draft.key == key and window.draft.text
  popup.editor({
    title = texts.title:format(subject_of(plan, plan.hashes[1]), words.shorten(plan.branch, 40)),
    label = notes_about(plan), default = draft or plan.message, verb = texts.verb,
    check = function(text)
      return not text:find("%S") and "Write a message" or nil
    end,
    submit = function(text)
      window.draft = { key = key, text = text }
      rewrite(window, plan, text, texts)
    end,
  })
end

local function plan_and_edit(window, args, texts)
  window.repo:rewrite_plan(args, function(plan, problem)
    if not window:alive() then
      return
    elseif problem then
      return runner.explain(texts.failed, problem)
    end
    edit(window, plan, texts)
  end)
end

function M.squash(window, target)
  plan_and_edit(window, { hashes = names.hashes_of(target), into_parent = not target.items }, {
    title = "Squash %d commits of %s into one", verb = "Squash", doing = "Squashing", done = "Squashed %d commits",
    failed = "Cannot squash these commits", question = "Squash and rewrite these commits?",
  })
end

function M.edit_message(window, target)
  plan_and_edit(window, { hashes = { target.item.hash } }, {
    title = "Message of %s in %s", verb = "Save Message", doing = "Changing the message", done = "Changed the message, it is %s now",
    failed = "Cannot change this message", question = "Change the message and rewrite these commits?",
  })
end

return M
