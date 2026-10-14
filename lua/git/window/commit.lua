local api = vim.api
local draft = require("git.window.draft")
local flows = require("git.flows")
local layout = require("git.window.layout")
local loader = require("git.window.load")
local message = require("git.window.message")
local navigation = require("git.window.navigation")
local panes = require("git.window.panes")
local shown = require("git.window.shown")
local status = require("git.window.status")
local targets = require("git.window.targets")
local view = require("git.window.view")
local M = {}

function M.toggle_files(window, files)
  if files and draft.choosing(window) then
    draft.toggle(window, files)
    view.render_details(window)
    view.render_bars(window)
  end
end

function M.files_here(window)
  if panes.current(window) == window.files and draft.choosing(window) then
    local row = window.files.rows[window.files:cursor()]
    return row and row.files
  end
end

local function focus_message(window)
  if not window.editor:visible() then
    layout.want(window, "details", true)
    layout.arrange(window)
  end
  api.nvim_set_current_win(window.editor.win)
  api.nvim_win_set_cursor(window.editor.win, { api.nvim_buf_line_count(window.editor.buf), 0 })
  vim.cmd("startinsert!")
end

function M.place(window, target)
  local pane = panes.current(window)
  target = target or pane == window.tree and targets.in_pane(window, pane, pane:cursor()) or nil
  if target and target.kind == "worktree" then
    return target.item
  end
  target = target and target.kind == "changes" and target or window.shown
  return target and target.kind == "changes" and target.item or window:here()
end

function M.open(window, place)
  local key = "changes in " .. place.path
  local row = window.picture and window.picture.row_of[key]
  if row then
    navigation.go_to_row(window, row)
    shown.show(window, targets.in_log(window, row))
    focus_message(window)
  elseif next(window.filter) and place.changes and place.changes.total > 0 then
    window.jump = key
    window.commit_next = place.path
    loader.clear_filters(window)
  else
    window.commit_next = place.path
  end
end

function M.submit(window, push)
  local current, place = draft.current(window)
  local files = draft.chosen_files(window)
  vim.cmd.stopinsert()
  if #files == 0 and not current.amend then
    return status.say(window, "Choose the files to commit first")
  elseif draft.is_blank(current.lines) then
    status.say(window, "Write a commit message first")
    return focus_message(window)
  end
  flows.commit(window, {
    place = place, files = files, lines = current.lines, amend = current.amend, push = push,
    all = #files == #draft.changed_files(window),
  })
end

function M.committed(window, order, result)
  local path = order.place.path
  local current = draft.of(path)
  if vim.deep_equal(current.lines, order.lines) then
    message.set_lines(window, path, current.saved or { "" }, true)
  end
  draft.stop_amend(current)
  local target = window.shown
  local is_shown = target and target.kind == "changes" and target.item.path == path
  if not window:alive() or not order.all or not is_shown then
    return
  end
  window.jump = result.commit
  if api.nvim_get_current_win() == window.editor.win then
    api.nvim_set_current_win(window.log.win)
  end
end

function M.uncommitted(window, order)
  local path = order.place.path
  local current = draft.of(path)
  if draft.is_blank(current.lines) then
    message.set_lines(window, path, order.lines, true)
    current.amend = order.amend
    current.saved = { "" }
    current.loaded = nil
  end
  window.jump = "changes in " .. path
end

return M
