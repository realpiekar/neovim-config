local api = vim.api
local shells = require("ui.terminal.shells")
local window = require("ui.terminal.window")
local switching = require("ui.terminal.switching")
local mouse = require("ui.terminal.mouse")
local M = {}
local tab_ns = api.nvim_create_namespace("terminal_tab")

local function in_layout(win)
  local config = api.nvim_win_get_config(win)
  while config.relative == "win" do
    config = api.nvim_win_get_config(config.win)
  end
  return config.relative == ""
end

local function on_window_entered()
  vim.schedule(function()
    local win = api.nvim_get_current_win()
    local term = shells.shown()
    if term and in_layout(win) then
      term:hide()
    end
  end)
end

local function on_buffer_entered(args)
  local term = shells.shown()
  if term and args.buf ~= term.buf and api.nvim_get_current_win() == term.win then
    window.move_out(term, term.buf)
  end
end

local function on_layout_changed()
  vim.schedule(function()
    local term = shells.shown()
    if term then
      shells.mark_read(term.buf)
      term:update()
      shells.refresh()
    end
  end)
end

local function on_tab_entered()
  on_layout_changed()
  mouse.on_release(switching.resume, tab_ns)
  vim.defer_fn(function()
    vim.on_key(nil, tab_ns)
  end, 500)
end

function M.setup()
  api.nvim_create_autocmd("WinEnter", { callback = on_window_entered })
  api.nvim_create_autocmd("BufEnter", { nested = true, callback = on_buffer_entered })
  api.nvim_create_autocmd("WinResized", { callback = on_layout_changed })
  api.nvim_create_autocmd("OptionSet", { pattern = { "cmdheight", "showtabline" }, callback = on_layout_changed })
  api.nvim_create_autocmd("TabEnter", { callback = on_tab_entered })
  api.nvim_create_autocmd("TabClosed", { callback = on_layout_changed })
end

return M
