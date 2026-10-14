local flows = require("git.flows")
local help = require("git.actions.help")
local menus = require("git.actions.menus")
local popup = require("popup")
local M = {}

local actions = {
  repository_menu = {
    label = "Git", direct = { "t" }, help = "Fetch, pull, push, new branch, new worktree",
    run = function(window)
      M.menu(window, { kind = "repository" }, window.menu_at)
    end,
  },
  help = {
    label = "Keys", direct = { "g?" }, help = "This help",
    run = function()
      M.help()
    end,
  },
}

for _, group in ipairs({
  require("git.actions.window"), require("git.actions.repository"), require("git.actions.committing"), require("git.actions.branch"),
  require("git.actions.commit"), require("git.actions.worktree"), require("git.actions.stash"), require("git.actions.file"),
  require("git.actions.copy"), require("git.actions.operation"),
}) do
  for id, action in pairs(group) do
    assert(actions[id] == nil, id)
    actions[id] = action
  end
end

M.actions = actions

local label_fields = {
  current = flows.current,
  main = function(window)
    return window.refs.main or "main"
  end,
  target = function(_, target)
    return flows.name_of(target)
  end,
  branch = function(_, target)
    return target.item.branch or flows.name_of(target)
  end,
}

function M.label(id, window, target)
  local label = actions[id].label
  if type(label) == "function" then
    return label(window, target)
  end
  return (label:gsub("{(%l+)}", function(field)
    return flows.quoted(label_fields[field](window, target))
  end))
end

function M.enabled(id, window, target)
  local action = actions[id]
  return not window.running[id] and (not action.enabled or action.enabled(window, target) and true or false)
end

function M.run(id, window, target)
  local action = actions[id]
  if M.enabled(id, window, target) or not window.running[id] and action.can_wait and action.can_wait(window, target) then
    action.run(window, target)
  elseif action.refused and not window.running[id] then
    window:say(action.refused(window, target))
  end
end

local function menu_item(id, window, target)
  local action = actions[id]
  return {
    label = M.label(id, window, target), key = action.key, enabled = M.enabled(id, window, target),
    action = function()
      action.run(window, target)
    end,
  }
end

function M.items(ids, window, target)
  local items = {}
  for _, id in ipairs(ids) do
    if id == "-" then
      items[#items + 1] = "-"
    elseif not actions[id].shown or actions[id].shown(window, target) then
      items[#items + 1] = menu_item(id, window, target)
    end
  end
  return items
end

function M.menu(window, target, at)
  window.menu_at = at
  popup.menu(M.items(menus.for_target(target), window, target), { at = at })
end

function M.help()
  popup.dialog({ title = "Git window", text = help.lines(actions), buttons = { { label = "Close" } } })
end

return M
