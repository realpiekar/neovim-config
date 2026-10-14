local api = vim.api
local shown = require("git.window.shown")
local status = require("git.window.status")
local targets = require("git.window.targets")
local M = {}

local follow_ms = 40

local function show_later(window, target)
  window:later("follow", follow_ms, function()
    shown.show(window, target)
  end)
end

function M.follow_log(window)
  window.outside_log = nil
  show_later(window, targets.in_log(window, window.log:cursor()))
end

local function follow_ref(window, own, item)
  local place = window.picture and window.picture.row_of[item.hash]
  window.outside_log = (own.kind == "stash" or not place) and own or nil
  if own.kind == "stash" then
    show_later(window, { kind = "stash", item = item })
  else
    show_later(window, place and targets.in_log(window, place) or { kind = "commit", item = { hash = item.hash } })
  end
end

local function id_of(item)
  return item.ref or item.path or item.hash
end

local function find_again(window, refs, own)
  local lists = {
    worktree = window.worktrees, branch = refs.locals, remote = refs.remotes, tag = refs.tags, stash = refs.stashes,
    head = { refs.head },
  }
  return vim.iter(lists[own.kind]):find(function(item)
    return item.hash and (own.kind == "head" or id_of(item) == id_of(own.item))
  end)
end

function M.is_outside_log_selected(window)
  return window.outside_log ~= nil and api.nvim_get_current_win() == window.tree.win
end

function M.follow_refreshed(window, refs)
  local own = window.outside_log
  local item = own and find_again(window, refs, own)
  if item then
    follow_ref(window, own, item)
  else
    M.follow_log(window)
  end
end

local function follow_tree(window)
  local row = window.tree.rows[window.tree:cursor()]
  if not row or not row.hash then
    return
  end
  local place = window.picture and window.picture.row_of[row.hash]
  if place then
    window.log:go_to(place)
    window.log:redraw()
  else
    status.say(window, "Its commit is not in the log shown here")
  end
  follow_ref(window, row.target, row.target.item or window.refs.head)
end

function M.follow(window, pane)
  if pane == window.log then
    M.follow_log(window)
  elseif pane == window.tree then
    follow_tree(window)
  end
end

function M.go_to_row(window, row)
  if api.nvim_get_current_win() == window.log.win then
    vim.cmd("normal! m'")
  end
  window.log:go_to(row)
  M.follow_log(window)
end

function M.go_to_entry(window, entry, kind)
  if entry then
    M.go_to_row(window, window.picture.row_of[entry.hash])
  else
    status.say(window, "No " .. kind .. " in the commits shown here")
  end
end

function M.select_in_tree(window, target)
  for index, row in ipairs(window.tree:visible() and window.tree.rows or {}) do
    local own = row.target
    if own and own.kind == target.kind and own.item and own.item == target.item then
      return window.tree:go_to(index)
    end
  end
end

return M
