local remote = require("git.flows.remote")
local runner = require("git.flows.runner")
local popup = require("popup")
local words = require("text")
local M = {}

local listed_files = 12

local function list_of(files)
  local lines = {}
  for index = 1, math.min(#files, listed_files) do
    lines[index] = "  " .. files[index].path
  end
  if #files > listed_files then
    lines[#lines + 1] = "  and " .. #files - listed_files .. " more"
  end
  return lines
end

local function choose_parts(files, commit)
  local partly = vim.tbl_filter(function(file)
    return file.staged and file.modified
  end, files)
  if #partly == 0 then
    return commit(false)
  end
  local function button(label, staged_only)
    return {
      label = label,
      action = function()
        commit(staged_only)
      end,
    }
  end
  popup.dialog({
    title = #partly == 1 and "This file is staged only in part" or #partly .. " files are staged only in part",
    text = vim.list_extend({ "Commit whole files, or only the staged parts?", "" }, list_of(partly)),
    buttons = { { label = "Cancel" }, button("Staged Parts", true), button("Whole Files", false) }, default = 3,
  })
end

local function undo_commit(window, order, result)
  local unstaged = {}
  for _, file in ipairs(order.files) do
    if not file.staged then
      unstaged[#unstaged + 1] = file.path
    end
  end
  return {
    label = "Undo",
    action = function()
      runner.act(window, "undo_commit", {
        path = order.place.path, branch = order.place.branch, target = result.before, expected = result.commit, unstaged = unstaged,
      }, {
        doing = "Undoing the commit", failed = "Cannot undo the commit",
        done = function()
          window:uncommitted(order)
          return "The commit is undone, its changes are back"
        end,
      })
    end,
  }
end

local function push_after_commit(window, branch)
  vim.schedule(function()
    if window:alive() then
      remote.push(window, { branch = branch })
    end
  end)
end

local function committed(window, order, result)
  window:committed(order, result)
  if order.push then
    push_after_commit(window, order.place.branch)
  end
  local hash = result.commit:sub(1, 8)
  local text = order.amend and "Amended the commit, it is " .. hash .. " now"
    or ("Committed %s as %s"):format(words.plural(#order.files, "file"), hash)
  return text, not result.unchanged and undo_commit(window, order, result) or nil
end

function M.commit(window, order)
  local place = order.place
  choose_parts(order.files, function(staged_only)
    runner.perform(window, "commit_files", {
      path = place.path, branch = place.branch, files = order.files, message = table.concat(order.lines, "\n"),
      staged_only = staged_only, amend = order.amend ~= nil, expected = order.amend,
    }, {
      question = "Amend and rewrite this commit?", verb = "Amend", doing = "Committing", failed = "Cannot commit",
      done = function(result)
        order.all = order.all and not staged_only
        return committed(window, order, result)
      end,
    })
  end)
end

return M
