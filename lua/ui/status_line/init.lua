local api = vim.api
local branch_bar = require("ui.branch_bar")
local comparison_tab = require("diff.comparison_tab")
local layout = require("ui.status_line.layout")
local parts = require("ui.status_line.parts")
local search_count = require("ui.status_line.search_count")
local terminal = require("ui.terminal")
local window_name = require("ui.status_line.window_name")
local M = {}

local parts_of_file = {
  "selection", "search", "position", "line_ending", "encoding", "indentation", "final_newline", "language",
}
local parts_of_diff, parts_of_other_diff_side = { "selection", "search", "position", "percentage" }, { "position", "percentage" }
local focused_window

local function is_floating(win)
  return api.nvim_win_get_config(win).relative ~= ""
end

local function follow_focus()
  local win = api.nvim_get_current_win()
  if not is_floating(win) then
    focused_window = win
  end
end

local function has_focus(win)
  local current = api.nvim_get_current_win()
  return win == (is_floating(current) and focused_window or current)
end

local function in_bottom_right_corner(win)
  local position = api.nvim_win_get_position(win)
  local bottom = position[1] + api.nvim_win_get_height(win) + 1 + vim.o.cmdheight
  return bottom >= vim.o.lines and position[2] + api.nvim_win_get_width(win) >= vim.o.columns
end

local function corner_items(win, width)
  if not in_bottom_right_corner(win) then
    return {}
  end
  local branch = branch_bar.item(width)
  return branch and { branch, terminal.item() } or { terminal.item() }
end

local function part_names(win, shown, is_diff)
  if is_diff then
    return has_focus(win) and parts_of_diff or parts_of_other_diff_side
  end
  return has_focus(win) and not shown.has_no_text and parts_of_file or {}
end

local function collect(win, names)
  local buf, items = api.nvim_win_get_buf(win), {}
  for _, name in ipairs(names) do
    local text, group = parts[name](win, buf)
    if text then
      items[#items + 1] = { name = name, text = " " .. text .. " ", group = group }
    end
  end
  return items
end

function M.render()
  local win = vim.g.statusline_winid
  local width, is_diff = api.nvim_win_get_width(win), comparison_tab.shows_diff(win)
  local corner, shown = corner_items(win, width), window_name.of(win)
  if is_diff then
    shown = { name = "", is_modified = shown.is_modified }
  end
  local room = width - layout.width(corner)
  local items = layout.fit(collect(win, part_names(win, shown, is_diff)), shown, room)
  local name = layout.name(shown, room - layout.width(items))
  return layout.markup(name) .. "%=" .. layout.markup(items) .. layout.markup(corner)
end

function M.setup()
  vim.g.qf_disable_statusline = 1
  vim.o.statusline = "%!v:lua.require'ui.status_line'.render()"
  api.nvim_create_autocmd({ "VimEnter", "WinEnter" }, {
    group = api.nvim_create_augroup("status_line", {}),
    callback = follow_focus,
  })
  search_count.setup()
end

return M
