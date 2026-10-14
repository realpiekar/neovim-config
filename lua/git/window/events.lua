local api, fn, uv = vim.api, vim.fn, vim.uv
local layout = require("git.window.layout")
local loader = require("git.window.load")
local log_view = require("git.window.log_view")
local navigation = require("git.window.navigation")
local panes = require("git.window.panes")
local M = {}

local function hide_cursor(window, hidden)
  if hidden and not window.guicursor then
    window.guicursor = vim.o.guicursor
    vim.o.guicursor = window.guicursor .. ",n-v:PopupNoCursor"
  elseif not hidden and window.guicursor then
    vim.o.guicursor = window.guicursor
    window.guicursor = nil
  end
end

local function track_mouse(window, on)
  if on and window.mousemoveevent == nil then
    window.mousemoveevent = vim.o.mousemoveevent
    vim.o.mousemoveevent = true
  elseif not on and window.mousemoveevent ~= nil then
    vim.o.mousemoveevent = window.mousemoveevent
    window.mousemoveevent = nil
  end
end

local function on(window, events, buf, action)
  api.nvim_create_autocmd(events, {
    group = window.group, buffer = buf,
    callback = function(args)
      if window:alive() and (buf or api.nvim_get_current_tabpage() == window.tab) then
        action(args)
      end
    end,
  })
end

local function watch_pane(window, pane)
  on(window, "WinEnter", pane.buf, function()
    local entered = pane.win == api.nvim_get_current_win()
    if entered then
      window.log.marked = nil
    end
    panes.mark_active(window)
    hide_cursor(window, pane ~= window.info and pane ~= window.editor and entered)
  end)
  on(window, "WinLeave", pane.buf, function()
    hide_cursor(window, false)
    if pane == window.editor then
      vim.cmd.stopinsert()
    end
  end)
  on(window, "WinNew", pane.buf, function()
    local win = api.nvim_get_current_win()
    vim.schedule(function()
      pane:close_copy(win)
    end)
  end)
end

local function watch_cursor(window)
  for _, pane in ipairs({ window.log, window.tree }) do
    on(window, "CursorMoved", pane.buf, function()
      navigation.follow(window, pane)
    end)
  end
  on(window, "ModeChanged", window.log.buf, function()
    if fn.mode() == "v" then
      vim.cmd("normal! V")
    end
  end)
  on(window, "WinEnter", window.banner.buf, function()
    if api.nvim_get_current_win() == window.banner.win then
      api.nvim_set_current_win(window.log.win)
    end
  end)
end

local function move_to_own_tab(window, win)
  if window:alive() and api.nvim_win_is_valid(win) and api.nvim_win_get_tabpage(win) == window.tab then
    api.nvim_set_current_win(win)
    vim.cmd.wincmd("T")
  end
end

local function watch_opened_files(window)
  on(window, "BufWinEnter", nil, function(args)
    local win = api.nvim_get_current_win()
    if vim.bo[args.buf].buftype == "" and args.file ~= "" and api.nvim_win_get_config(win).relative == "" then
      vim.schedule(function()
        move_to_own_tab(window, win)
      end)
    end
  end)
end

local function watch_sizes(window)
  on(window, "WinScrolled", nil, function()
    if window.stale and window.log:visible() then
      log_view.compose_visible(window)
    end
  end)
  on(window, "WinResized", nil, function()
    layout.fit(window)
  end)
  on(window, "VimResized", nil, function()
    layout.arrange(window)
  end)
end

local function watch_focus(window)
  on(window, { "FocusGained", "TabEnter" }, nil, function()
    track_mouse(window, true)
    window.next_worktrees = 0
    loader.tick(window)
  end)
  on(window, "TabLeave", nil, function()
    track_mouse(window, false)
  end)
end

local function pane_closed(window, win)
  if win == window.log.win then
    return vim.schedule(function()
      window:close()
    end)
  elseif win == window.tree.win then
    layout.want(window, "tree", false)
  elseif win == window.files.win or win == window.info.win or win == window.editor.win then
    layout.want(window, "details", false)
  else
    return
  end
  vim.schedule(function()
    if window:alive() then
      layout.arrange(window)
    end
  end)
end

local function watch_closing(window)
  api.nvim_create_autocmd("WinClosed", {
    group = window.group,
    callback = function(args)
      pane_closed(window, tonumber(args.match))
    end,
  })
  api.nvim_create_autocmd("TabClosed", {
    group = window.group,
    callback = function()
      if not api.nvim_tabpage_is_valid(window.tab) then
        window:destroy()
      end
    end,
  })
end

local function start_clock(window)
  window.timers.clock = uv.new_timer()
  window.timers.clock:start(window.tick_ms, window.tick_ms, vim.schedule_wrap(function()
    if window:alive() then
      loader.tick(window)
    end
  end))
end

function M.start(window)
  window.group = api.nvim_create_augroup("git_window_" .. window.tab, {})
  for _, pane in ipairs(panes.columns(window)) do
    watch_pane(window, pane)
  end
  watch_cursor(window)
  watch_opened_files(window)
  watch_sizes(window)
  watch_focus(window)
  watch_closing(window)
  start_clock(window)
  hide_cursor(window, true)
  track_mouse(window, true)
end

function M.stop(window)
  hide_cursor(window, false)
  track_mouse(window, false)
  api.nvim_del_augroup_by_id(window.group)
  for _, timer in pairs(window.timers) do
    timer:close()
  end
end

return M
