local api = vim.api
local draft = require("git.window.draft")
local message = require("git.window.message")
local panes = require("git.window.panes")
local targets = require("git.window.targets")
local view = require("git.window.view")
local words = require("text")
local M = {}

local typing_pause = 300
local slow_ms = 200

local function swap(window, from, to)
  local win = from.win
  from.win = nil
  vim.wo[win][0].winfixbuf = false
  api.nvim_win_set_buf(win, to.buf)
  to:attach(win)
  panes.fix_sizes(window)
  panes.mark_active(window)
end

function M.choose_pane(window)
  local place = draft.committing(window)
  local wanted, other = window.info, window.editor
  if place then
    wanted, other = window.editor, window.info
    message.load(window, place.path)
  end
  if other:visible() then
    swap(window, other, wanted)
  end
end

local function read_branches(window, target)
  window.repo:branches_with(target.item.hash, function(branches)
    if window:alive() and window.shown == target and window.details and branches then
      window.details.commit.branches = branches
      view.render_info(window)
    end
  end)
end

local function stop_reading(window)
  if window.reading then
    window.reading.stop()
    window.reading = nil
    window.timers.slow:stop()
  end
end

local function details_of(target, result, problem)
  if problem then
    return { target = target, note = words.clean(problem) }
  elseif target.kind == "changes" then
    return { target = target, files = result, path = target.item.path }
  elseif target.kind == "stash" then
    return { target = target, files = result.files, stash = result }
  end
  return { target = target, files = result.files, commit = result }
end

local function request(window, target, arrived)
  if target.kind == "changes" then
    return window.repo:changes(target.item.path, arrived)
  elseif target.kind == "stash" then
    return window.repo:stash_show(target.item.hash, arrived)
  end
  return window.repo:commit_details(target.item.hash, arrived)
end

local function read(window, target, again)
  stop_reading(window)
  local reading
  window:later("slow", slow_ms, function()
    if not again and window.reading == reading then
      window.details = { target = target, note = "Loading…" }
      view.render_details(window)
    end
  end)
  reading = request(window, target, function(result, problem)
    window.reading = nil
    if not window:alive() then
      return
    end
    window.timers.slow:stop()
    window.details = details_of(target, result, problem)
    if window.details.commit then
      read_branches(window, target)
    end
    view.render_details(window)
    view.render_bars(window)
  end)
  window.reading = reading
end

function M.show(window, target)
  if targets.same(target, window.shown) then
    return
  elseif message.is_typing(window) then
    return window:later("follow", typing_pause, function()
      M.show(window, target)
    end)
  end
  window.shown = target
  window.all_branches = false
  M.choose_pane(window)
  if target then
    return read(window, target)
  end
  stop_reading(window)
  window.details = { note = "No commit is selected" }
  view.render_details(window)
  view.render_bars(window)
end

local function rename_stash(window, shown)
  for _, stash in ipairs(window.refs.stashes) do
    if stash.hash == shown.item.hash then
      shown.item = stash
    end
  end
  if window.details and window.details.stash then
    view.render_info(window)
  end
end

function M.refresh(window)
  local shown = window.shown
  if shown and shown.kind == "changes" then
    local target = targets.in_log(window, window.log:cursor())
    if targets.same(target, shown) then
      window.shown = target
      message.forget_old_amend(window, target.item)
      M.choose_pane(window)
      read(window, target, true)
    end
  elseif shown and shown.kind == "commit" and window.details and not window.reading then
    read_branches(window, shown)
  elseif shown and shown.kind == "stash" then
    rename_stash(window, shown)
  end
end

return M
