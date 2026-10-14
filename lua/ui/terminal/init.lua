local api = vim.api
local shells = require("ui.terminal.shells")
local window = require("ui.terminal.window")
local switching = require("ui.terminal.switching")
local mouse = require("ui.terminal.mouse")
local bar = require("ui.terminal.bar")
local handlers = "v:lua.require'ui.terminal'."

local M = {
  main_window = window.main_window,
  on_release = mouse.on_release,
  resume = switching.resume,
  uncover = switching.uncover,
  toggle = switching.toggle,
  new = switching.new,
  cycle = switching.cycle,
  pick = switching.pick,
  click_tab = mouse.click_tab,
  click_marker = mouse.click_marker,
  click_close = mouse.click_close,
  click_new = mouse.click_new,
  click_bar = mouse.click_bar,
  click_toggle = mouse.click_toggle,
}

function M.winbar()
  return bar.winbar(shells.tabs, api.nvim_get_current_buf(), api.nvim_win_get_width(0), handlers)
end

function M.item()
  return bar.item(shells.tabs, handlers)
end

function M.setup()
  window.winbar = "%{%" .. handlers .. "winbar()%}"
  mouse.setup()
  require("ui.terminal.notifications").setup()
  require("ui.terminal.closing").setup()
  require("ui.terminal.layout").setup()
  require("ui.terminal.quitting").setup()
end

return M
