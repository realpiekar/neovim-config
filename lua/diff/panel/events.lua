local api = vim.api
local registry = require("diff.registry")
local review = require("diff.review")
local unified_diff = require("diff.unified")
local list = require("diff.panel.list")
local navigation = require("diff.panel.navigation")
local queue = require("diff.panel.queue")
local sides = require("diff.panel.sides")
local windows = require("diff.panel.windows")
local M = {}

local valid = require("diff.window").valid
local follow_ms = 60

local function follow_cursor_when_still(panel)
  local moves = 0
  return function()
    moves = moves + 1
    local own = moves
    vim.defer_fn(function()
      if own == moves and api.nvim_get_current_win() == panel.panel_win then
        navigation.follow_cursor(panel)
      end
    end, follow_ms)
  end
end

local function keep_another_window(panel, closed)
  if closed ~= panel.panel_win then
    return
  end
  for _, win in ipairs(vim.fn.win_findbuf(panel.buf)) do
    if win ~= closed then
      panel.panel_win = win
    end
  end
end

local function draw_again(panel)
  list.render(panel)
  if panel.current_file > 0 then
    list.mark_current_file(panel, panel.current_file)
  end
end

local function dispose(panel)
  panel.closed = true
  review.forget(panel)
  unified_diff.close(panel.right_win)
  vim.schedule(function()
    sides.release(panel)
  end)
end

function M.watch(panel)
  local function on(event, callback, once)
    api.nvim_create_autocmd(event, { buffer = panel.buf, callback = callback, once = once })
  end
  on("CursorMoved", follow_cursor_when_still(panel))
  on("WinEnter", vim.schedule_wrap(function()
    windows.reveal_when_entered(panel)
  end))
  on("WinClosed", function(args)
    keep_another_window(panel, tonumber(args.match))
  end)
  on("BufReadCmd", function()
    draw_again(panel)
  end)
  on("BufWipeout", function()
    dispose(panel)
  end, true)
end

local function relabel_resized()
  local panel = registry.current_panel()
  if panel and vim.list_contains(vim.v.event.windows, panel.panel_win) then
    list.label_folds(panel)
  end
end

local function fit_to_editor()
  local panel = registry.current_panel()
  if panel and valid(panel.panel_win) and panel.columns ~= vim.o.columns then
    panel.columns = vim.o.columns
    windows.fit(panel)
    windows.even_sides(panel)
  end
end

local function refresh_written(args)
  local file = api.nvim_buf_get_name(args.buf)
  for _, panel in ipairs(vim.bo[args.buf].buftype == "" and registry.panels() or {}) do
    if not panel.target and vim.startswith(file, panel.origin.folder .. "/") then
      queue.refresh(panel)
    end
  end
end

local catch_up_soon = vim.schedule_wrap(function()
  local panel = registry.current_panel()
  if panel then
    queue.catch_up(panel)
  end
end)

local function follow_opened_file(args)
  local panel, win = registry.current_panel(), api.nvim_get_current_win()
  if not panel or panel.placing or not registry.is_side(panel, win) then
    return
  end
  vim.schedule(function()
    local index = not panel.closed and valid(win) and api.nvim_win_get_buf(win) == args.buf
      and registry.listed_index(panel, args.buf)
    if index then
      navigation.go_to(panel, index)
    end
  end)
end

local function forget_moved_windows()
  for _, panel in ipairs(registry.panels()) do
    for _, name in ipairs({ "left_win", "right_win" }) do
      local win = panel[name]
      if valid(win) and api.nvim_win_get_tabpage(win) ~= panel.tab then
        unified_diff.close(win)
        panel[name] = nil
      end
    end
  end
end

function M.watch_editor()
  local group = api.nvim_create_augroup("change_list", {})
  local function on(events, callback, pattern)
    api.nvim_create_autocmd(events, { group = group, callback = callback, pattern = pattern })
  end
  on("WinResized", relabel_resized)
  on({ "VimResized", "TabEnter" }, fit_to_editor)
  on("BufWritePost", refresh_written)
  on("WinEnter", catch_up_soon)
  on("ModeChanged", catch_up_soon, "*:n")
  on("BufWinEnter", follow_opened_file)
  on("TabNewEntered", forget_moved_windows)
end

return M
