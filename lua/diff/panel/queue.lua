local api = vim.api
local change_signs = require("diff.signs")
local git_changes = require("git.changes")
local unified_diff = require("diff.unified")
local comparison = require("diff.panel.comparison")
local file_change = require("diff.panel.file_change")
local list = require("diff.panel.list")
local sides = require("diff.panel.sides")
local valid = require("diff.window").valid
local M = {}

local function in_front(panel)
  return valid(panel.panel_win) and api.nvim_get_current_tabpage() == panel.tab
end

local function folder_gone(panel)
  return vim.uv.fs_stat(panel.origin.folder) == nil
end

local function usable(panel)
  local gone = folder_gone(panel)
  if gone then
    vim.notify("Folder is gone: " .. panel.origin.folder, vim.log.levels.WARN)
  end
  return not gone
end

local function want(panel, request)
  local waiting = panel.wanted
  if not usable(panel) then
    return false
  elseif waiting and waiting.path == request.path and waiting.side == request.side then
    request.focus = request.focus or waiting.focus
    request.done = request.done or waiting.done
  end
  panel.wanted = request
  return true
end

local function may_replace_shown(panel)
  local mode = api.nvim_get_mode().mode
  return in_front(panel) and (mode == "n" or mode == "nt") and valid(panel.right_win)
    and api.nvim_win_get_buf(panel.right_win) == panel.shown.buf
end

local function is_up_to_date(panel, entry)
  local view = unified_diff.view(panel.right_win)
  local rendered = panel.shown_layout == "split" or view and api.nvim_buf_is_loaded(view.base)
  return rendered and panel.shown.entry and file_change.same_sides(entry, panel.shown.entry)
end

local function changes_undone(panel)
  local shown = panel.shown
  return shown.entry and shown.base == panel.base and (#panel.entries == 0 or not shown.emptied)
    and file_change.exists(shown.entry, "base") and file_change.exists(shown.entry, "target")
    and vim.uv.fs_stat(panel.origin.folder .. "/" .. shown.entry.path) ~= nil
end

local function renamed_from(entries, shown)
  return shown and vim.iter(entries):find(function(entry)
    return entry.oldpath == shown.path
  end)
end

local function match_shown_to_list(panel)
  if not may_replace_shown(panel) then
    return
  end
  local shown, entry = panel.shown, panel.entries[panel.current_file]
  if entry and is_up_to_date(panel, entry) then
    shown.entry, shown.index, shown.base, shown.emptied = entry, panel.current_file, panel.base, false
    return
  elseif not entry and changes_undone(panel) then
    shown.emptied = #panel.entries == 0
    return
  end
  entry = entry or renamed_from(panel.entries, shown.entry) or panel.entries[math.min(shown.index, #panel.entries)]
  if entry then
    want(panel, { path = entry.path })
  elseif shown.entry then
    comparison.show_nothing(panel)
  end
end

local function reload(panel)
  panel.stale = false
  local listing = git_changes.list(panel.origin.repo, panel.request)
  if not valid(panel.panel_win) then
    return
  end
  list.update(panel, listing)
  if not (panel.wanted and panel.nodes[panel.wanted.path]) then
    panel.wanted = nil
    match_shown_to_list(panel)
  end
end

local function listed_under(panel, path)
  local node = panel.nodes[path]
  return node and vim.list_slice(panel.entries, node.first, node.last) or {}
end

local function stage_next(panel)
  local request = table.remove(panel.staging, 1)
  local entries = listed_under(panel, request.path)
  if vim.iter(entries):any(function(entry) return entry.touched end) then
    reload(panel)
    entries = listed_under(panel, request.path)
  end
  if git_changes.stage(panel.origin.repo, entries, request.how) then
    for _, entry in ipairs(entries) do
      entry.touched = true
    end
    panel.stale = true
    change_signs.changed(panel.origin.folder)
  end
end

local function show_side(panel, entry, side)
  local buf = sides.open(panel, entry, side)
  if in_front(panel) then
    vim.cmd("tab sbuffer " .. buf)
  end
end

local function show_file(panel, node)
  local gone = not file_change.exists(node.entry, "target")
  local buf, loaded = sides.open(panel, node.entry, gone and "base" or "target")
  local base_buf = sides.open(panel, node.entry, gone and "target" or "base")
  if not in_front(panel) then
    return false
  end
  comparison.show_file(panel, node.first, buf, base_buf, not loaded)
  return true
end

local function show_wanted(panel)
  local request = panel.wanted
  panel.opening, panel.wanted = request, nil
  if request.message then
    comparison.show_message(panel)
  else
    local node = panel.nodes[request.path]
    if request.side then
      return show_side(panel, node.entry, request.side)
    elseif not show_file(panel, node) then
      panel.wanted = panel.wanted or request
      return
    end
  end
  if request.focus then
    api.nvim_set_current_win(panel.right_win)
  end
  if request.done then
    request.done()
  end
end

local function next_task(panel)
  if panel.staging[1] then
    return stage_next
  elseif panel.wanted and in_front(panel) then
    return show_wanted
  elseif panel.stale and valid(panel.panel_win) then
    return reload
  end
end

local function drain(panel)
  panel.busy = true
  local task = next_task(panel)
  while task do
    local ok, problem = pcall(task, panel)
    panel.opening, panel.placing = nil, false
    if not ok and not folder_gone(panel) then
      vim.notify(problem, vim.log.levels.ERROR)
    end
    task = next_task(panel)
  end
  panel.busy = false
end

local function work(panel)
  if not panel.busy then
    git_changes.start(function()
      drain(panel)
    end)
  end
end

function M.show_now(panel, request)
  panel.wanted = request
  drain(panel)
end

function M.ask(panel, request)
  if want(panel, request) then
    work(panel)
  end
end

function M.stage(panel, node, how)
  if usable(panel) and node then
    table.insert(panel.staging, { how = how, path = node.path })
    work(panel)
  end
end

function M.refresh(panel)
  if not folder_gone(panel) then
    panel.stale = true
    work(panel)
  end
end

function M.catch_up(panel)
  if panel.busy then
    return
  elseif not panel.wanted then
    match_shown_to_list(panel)
  end
  if panel.wanted then
    work(panel)
  end
end

return M
