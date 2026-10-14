local go_to_definition = require("navigation.go_to_definition")
local origins = require("navigation.origin")
local preview = require("navigation.preview")
local terminal_links = require("ui.terminal_links")
local usages = require("navigation.usages")
local warm_up = require("navigation.warm_up")

local api = vim.api
local M = {}

local function go_under_mouse()
  local mouse = vim.fn.getmousepos()
  if mouse.winid == 0 or mouse.line == 0 or not origins.file_of(api.nvim_win_get_buf(mouse.winid)) then
    return terminal_links.open_under_mouse()
  end
  api.nvim_set_current_win(mouse.winid)
  api.nvim_win_set_cursor(mouse.winid, { mouse.line, math.max(mouse.column - 1, 0) })
  go_to_definition.go()
end

function M.setup()
  vim.keymap.set("n", "gd", go_to_definition.go, { desc = "Go to Definition" })
  vim.keymap.set("n", "grr", usages.at_cursor, { desc = "Find Usages" })
  vim.keymap.set("n", "K", preview.show, { desc = "Preview Definition" })
  vim.keymap.set("n", "<C-LeftMouse>", go_under_mouse, { desc = "Go to Definition Under Mouse" })
  warm_up.setup()
end

return M
