local actions = require("git.actions")
local git_repo = require("git.repo")
local query = require("git.filters.query")
local sessions = require("git.branch_menu.session")
local popup = require("popup")
local words = require("text")
local M = {}

local most_locals, most_remotes, widest_name = 12, 6, 50

local function open_actions(session, branch)
  local kind = vim.startswith(branch.ref, "refs/heads/") and "branch" or "remote"
  actions.menu(session, { kind = kind, item = branch }, "mouse")
end

local function branch_items(session, branches, limit)
  return vim.tbl_map(function(branch)
    return {
      label = words.shorten(branch.name, widest_name), chosen = branch.ref == session.refs.head.ref,
      action = function()
        open_actions(session, branch)
      end,
    }
  end, vim.list_slice(branches, 1, limit))
end

local function find_branch(session)
  local names, by_name = query.branches(session.refs)
  vim.ui.select(names, { prompt = "Branch" }, function(name)
    if name then
      open_actions(session, by_name[name])
    end
  end)
end

local function find_item(session)
  return {
    label = "Find Branch…", key = "/", enabled = #session.refs.locals + #session.refs.remotes > 0,
    action = function()
      find_branch(session)
    end,
  }
end

function M.items(session)
  local repository = { kind = "repository" }
  local items = actions.items({ "open_conflicts", "continue_operation", "abort_operation", "-" }, session, repository)
  vim.list_extend(items, branch_items(session, session.refs.locals, most_locals))
  items[#items + 1] = "-"
  vim.list_extend(items, branch_items(session, session.refs.remotes, most_remotes))
  vim.list_extend(items, { "-", find_item(session) })
  vim.list_extend(items, actions.items({ "new_branch_here" }, session, repository))
  items[#items + 1] = { label = "Open Git Tree", key = "t", action = session.git_window.toggle }
  return items
end

function M.open(root, git_window)
  git_repo.open(root, function(repo, problem)
    if problem then
      return vim.notify(problem, vim.log.levels.WARN)
    end
    sessions.load(repo, git_window, function(session)
      popup.menu(M.items(session), { at = "mouse" })
    end)
  end)
end

return M
