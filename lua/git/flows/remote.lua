local merging = require("git.flows.merging")
local runner = require("git.flows.runner")
local popup = require("popup")
local words = require("text")
local plural = words.plural
local M = {}

local shown_commits = 12

local function fetched(result)
  local parts = {}
  if result.changed > 0 then
    parts[1] = plural(result.changed, "branch", "branches") .. " changed"
  end
  if #result.pruned > 0 then
    parts[#parts + 1] = plural(#result.pruned, "branch", "branches") .. " gone from the server"
  end
  return #parts > 0 and "Fetched: " .. table.concat(parts, ", ") or "Fetched, nothing new"
end

function M.fetch(window)
  runner.act(window, "fetch", {}, { doing = "Fetching", failed = "The fetch did not work", done = fetched })
end

local function offer_fetch(window, name)
  return {
    rejected = function(problem)
      runner.offer({
        title = name .. " has changed on the server", text = problem, verb = "Fetch", preferred = true,
        action = function()
          M.fetch(window)
        end,
      })
    end,
  }
end

local function pushed(result)
  return result.up_to_date and result.name .. " is up to date already" or "Pushed to " .. result.name
end

local function force_push(window, args, target)
  args.force, args.expected = true, target.expected
  runner.perform(window, "push", args, {
    always_ask = true, verb = "Force Push", failed = "The push did not work", doing = "Pushing to " .. target.name, done = pushed,
    on = offer_fetch(window, target.name),
    question = ("%s has %s that %s does not have"):format(target.name, plural(target.behind, "commit"), target.branch),
    text = function()
      return { "Pull or merge them first, or replace them on the server with a force push." }
    end,
  })
end

local function push_question(target, commits)
  if not target.expected then
    return ("Push %s to %s?"):format(words.shorten(target.branch, 40), target.remote),
      { "This creates the branch on " .. target.remote .. ".", plural(target.ahead, "commit") .. " to send." }
  end
  local text = {}
  for index, commit in ipairs(commits) do
    text[index] = commit.hash:sub(1, 8) .. "  " .. commit.subject
  end
  if target.ahead > #commits then
    text[#text + 1] = "and " .. target.ahead - #commits .. " more"
  end
  return ("Push %s to %s?"):format(plural(target.ahead, "commit"), target.name), text
end

local function confirm_push(window, args, target, commits)
  local title, text = push_question(target, commits)
  runner.offer({
    title = title, text = text, verb = "Push", preferred = true,
    action = function()
      runner.act(window, "push", args, {
        doing = "Pushing to " .. target.name, failed = "The push did not work", done = pushed, on = offer_fetch(window, target.name),
      })
    end,
  })
end

local function push_to(window, args, target)
  if target.behind > 0 then
    force_push(window, args, target)
  elseif not target.expected then
    confirm_push(window, args, target, {})
  elseif target.ahead == 0 then
    window:say(target.name .. " is up to date already")
  else
    local commits = {}
    window.repo:log({ refs = { target.expected .. ".." .. target.hash }, limit = shown_commits }, function(batch)
      vim.list_extend(commits, batch)
    end, function()
      confirm_push(window, args, target, commits)
    end)
  end
end

local function choose_target(window, branch, target)
  local function to(name)
    return {
      label = "To " .. target.remote .. "/" .. words.shorten(name, 24),
      action = function()
        M.push(window, { branch = branch, target = name })
      end,
    }
  end
  popup.dialog({
    title = ("%s follows %s"):format(target.branch, target.name), text = "Where should it be pushed?",
    buttons = { { label = "Cancel" }, to(target.target), to(target.branch) },
  })
end

function M.push(window, args)
  window.repo:push_target(args, function(target, problem)
    if problem then
      runner.explain("Cannot push", problem)
    elseif target.other_name then
      choose_target(window, args.branch, target)
    else
      push_to(window, { branch = args.branch, target = target.target, remote = target.remote }, target)
    end
  end)
end

function M.push_tag(window, tag)
  runner.act(window, "push", { tag = tag.name }, { doing = "Pushing " .. tag.name, failed = "The push did not work", done = pushed })
end

local function choose_how_to_join(window, branch, problem)
  popup.dialog({
    title = "How should the changes be joined?", text = problem,
    buttons = { { label = "Cancel" }, {
      label = "Merge",
      action = function()
        merging.merge(window, branch.upstream_ref, branch.upstream)
      end,
    }, {
      label = "Rebase",
      action = function()
        merging.rebase(window, branch.upstream_ref, branch.upstream)
      end,
    } },
  })
end

function M.pull(window, branch)
  local is_head = branch.name == window.refs.head.branch
  runner.act(window, "pull", { branch = branch.name }, {
    doing = "Pulling " .. branch.name, failed = "Cannot update " .. branch.name,
    done = function(result)
      return result.updated == 0 and branch.name .. " is up to date" or branch.name .. ": " .. plural(result.updated, "new commit")
    end,
    on = {
      diverged = is_head and function(problem)
        choose_how_to_join(window, branch, problem)
      end or nil,
    },
  })
end

function M.delete_on_remote(window, branch)
  runner.perform(window, "delete_remote_branch", { name = branch.name, expected = branch.hash }, {
    always_ask = true, question = "Delete " .. words.shorten(branch.name, 40) .. " on the server?", verb = "Delete on Remote",
    doing = "Deleting " .. branch.name, failed = "Cannot delete " .. branch.name, on = offer_fetch(window, branch.name),
    text = function(lines)
      return { "It disappears for everybody who uses " .. branch.remote .. "."
        .. (#lines == 0 and " All its commits are also in other branches." or "") }
    end,
    done = function(result)
      return ("Deleted %s, it was at %s"):format(branch.name, result.hash:sub(1, 8))
    end,
  })
end

return M
