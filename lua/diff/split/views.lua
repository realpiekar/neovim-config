local api = vim.api
local code_diff = require("diff.algorithm")
local diff_window = require("diff.window")
local folds = require("diff.split.folds")
local hunk_list = require("diff.hunks")
local native_diff = require("diff.split.native_diff")
local paint = require("diff.split.paint")
local registry = require("diff.registry")
local scroll = require("diff.split.scroll")
local M = {}
local views = {}
local compared, max_compared = {}, 4

local function compare(old, new, moved)
  local ignore_spacing = vim.g.diff_ignore_whitespace or false
  local key = { table.concat(old, "\n"), table.concat(new, "\n"), moved or false, ignore_spacing }
  for index, entry in ipairs(compared) do
    if vim.deep_equal(entry.key, key) then
      table.insert(compared, 1, table.remove(compared, index))
      return entry.hunks
    end
  end
  local hunks = code_diff.hunks(old, new, moved, ignore_spacing)
  table.insert(compared, 1, { key = key, hunks = hunks })
  compared[max_compared + 1] = nil
  return hunks
end

local function intact(view)
  for index, win in ipairs(view.wins) do
    if not api.nvim_win_is_valid(win) or api.nvim_win_get_tabpage(win) ~= view.tab
      or api.nvim_win_get_buf(win) ~= view.sides[index].buf then
      return false
    end
  end
  return true
end

local function leading(view)
  return api.nvim_get_current_win() == view.wins[1] and 1 or 2
end

local function announce(view)
  if M.on_update then
    M.on_update(view.tab)
  end
end

function M.view(tab)
  return views[tab or api.nvim_get_current_tabpage()]
end

function M.side(win)
  for _, view in pairs(views) do
    for side, shown in ipairs(view.wins) do
      if shown == win then
        return side, view
      end
    end
  end
end

function M.sync()
  local view = M.view()
  if view and intact(view) then
    scroll.sync(view, leading(view))
  end
end

function M.pin()
  local view = M.view()
  if view then
    scroll.pin(view)
    M.sync()
  end
end

local function match_folds(view)
  if not diff_window.inserting() and folds.match(view, leading(view)) then
    scroll.realign(view, leading(view))
    announce(view)
  end
end

local function compare_sides(view)
  local old, new = unpack(vim.tbl_map(function(side)
    return api.nvim_buf_get_lines(side.buf, 0, -1, false)
  end, view.sides))
  view.stale = false
  view.moved = registry.moved_lines(view.tab)
  view.hunks = compare(old, new, view.moved)
  view.groups = vim.tbl_map(hunk_list.region, hunk_list.merge(view.hunks))
  view.aligned = vim.g.diff_aligned or false
end

function M.update(tab)
  local view = M.view(tab)
  if not view or not intact(view) then
    return
  end
  local leader = view.wins[leading(view)]
  local topfill = api.nvim_win_call(leader, vim.fn.winsaveview).topfill
  local had_changes = view.groups and view.groups[1] ~= nil
  compare_sides(view)
  scroll.reset(view)
  paint.paint(view)
  folds.fold_unchanged(view, had_changes)
  if topfill > 0 then
    api.nvim_win_call(leader, function()
      vim.fn.winrestview({ topfill = view.aligned and topfill or 0 })
    end)
  end
  match_folds(view)
  scroll.sync(view, leading(view))
  announce(view)
end

local function update_soon(view)
  if view.queued then
    return
  end
  view.queued = true
  vim.schedule(function()
    view.queued = false
    if views[view.tab] == view then
      M.update(view.tab)
    end
  end)
end

local function watch(view, buf)
  api.nvim_buf_attach(buf, false, {
    on_lines = function(_, _, _, _, last, new_last)
      if views[view.tab] ~= view then
        return true
      end
      view.stale = true
      if not diff_window.inserting() or view.aligned and last ~= new_last then
        update_soon(view)
      end
    end,
    on_reload = function()
      update_soon(view)
    end,
  })
end

function M.update_all()
  for tab in pairs(views) do
    M.update(tab)
  end
end

function M.update_stale()
  for _, view in pairs(views) do
    if view.stale then
      update_soon(view)
    end
  end
end

local function close(view)
  views[view.tab] = nil
  paint.clear(view)
  for _, win in ipairs(view.wins) do
    if api.nvim_win_is_valid(win) then
      diff_window.unfold(win)
      diff_window.unstyle(win)
    end
  end
  announce(view)
end

function M.close(win)
  local _, view = M.side(win)
  if view then
    close(view)
  end
end

function M.close_broken()
  for _, view in pairs(views) do
    if not intact(view) then
      close(view)
    end
  end
end

function M.open(left, right)
  local view = { tab = api.nvim_win_get_tabpage(left), wins = { left, right }, sides = {} }
  if views[view.tab] then
    close(views[view.tab])
  end
  native_diff.switch(view.wins, "diffoff")
  for side, win in ipairs(view.wins) do
    diff_window.style(win, { signcolumn = "no" })
    view.sides[side] = { buf = api.nvim_win_get_buf(win), ns = diff_window.namespace("review_split", win) }
    watch(view, view.sides[side].buf)
  end
  views[view.tab] = view
  M.update(view.tab)
end

function M.match_folds_soon(win)
  local _, view = M.side(win)
  if not view or view.checking then
    return
  end
  view.checking = true
  vim.schedule(function()
    view.checking = false
    if views[view.tab] == view and not view.stale and intact(view) then
      match_folds(view)
    end
  end)
end

return M
