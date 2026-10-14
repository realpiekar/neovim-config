local api, fn = vim.api, vim.fn
local actions = require("git.actions")
local input = require("git.window.input")
local navigation = require("git.window.navigation")
local Pane = require("git.pane")
local panes = require("git.window.panes")
local targets = require("git.window.targets")
local selection = require("editing.selection")
local M = {}

local wheel_steps = {
  ["<ScrollWheelDown>"] = 3, ["<ScrollWheelUp>"] = -3, ["<ScrollWheelLeft>"] = 0, ["<ScrollWheelRight>"] = 0,
}

local function native(key, now)
  api.nvim_feedkeys(vim.keycode(key), now and "nx" or "n", false)
end

local function is_own(window, hit)
  return hit and (hit.pane == window.banner or vim.tbl_contains(panes.columns(window), hit.pane))
end

local function press_editor(window)
  api.nvim_set_current_win(window.editor.win)
  api.nvim_feedkeys(vim.keycode("<Esc>i<LeftMouse>"), "ni", false)
end

local function follow_on_release(window, target)
  window.on_release = function()
    input.follow_link(window, target)
  end
end

local function press_bar(window, hit)
  if hit.target then
    follow_on_release(window, hit.target)
  elseif hit.area ~= "winbar" and hit.area ~= "text" then
    native("<LeftMouse>")
  end
end

local function press_row(window, hit)
  native("<LeftMouse>", true)
  local row = hit.pane:row(hit.row)
  if hit.target then
    follow_on_release(window, hit.target)
  elseif row and row.fold then
    input.toggle_fold(window, hit.pane, row)
  end
end

local function left_press(window)
  local hit = Pane.at(fn.getmousepos())
  window.pressed = hit
  window.on_release = nil
  if not is_own(window, hit) then
    return native("<LeftMouse>")
  end
  window.menu_at = "mouse"
  if hit.pane == window.editor and (hit.area == "text" or hit.area == "empty") then
    press_editor(window)
  elseif hit.pane == window.banner or hit.area == "winbar" or hit.area == "statusline" then
    press_bar(window, hit)
  elseif hit.area == "empty" then
    api.nvim_set_current_win(hit.pane.win)
  elseif hit.area == "separator" then
    native("<LeftMouse>")
  else
    press_row(window, hit)
  end
end

local function can_drag(window)
  local hit = window.pressed
  if not is_own(window, hit) then
    return true
  end
  local movable = hit.area == "separator" or hit.area == "statusline" or hit.area == "text" and hit.pane.selectable
  return movable and not hit.target
end

local function drag(window, key)
  if can_drag(window) then
    native(key)
  end
end

local function left_release(window, key)
  local action = window.on_release
  window.on_release = nil
  if action then
    return action()
  end
  drag(window, key)
end

local function wheel(window, key)
  local hit = Pane.at(fn.getmousepos())
  if not is_own(window, hit) then
    return native(key)
  end
  hit.pane:scroll(wheel_steps[key])
end

local function double_press(window)
  local hit = Pane.at(fn.getmousepos())
  window.on_release = nil
  if not is_own(window, hit) or hit.pane == window.info or hit.pane == window.editor and hit.area == "text" then
    return native("<2-LeftMouse>")
  end
  local row = hit.area == "text" and hit.pane:row(hit.row)
  if hit.target and hit.target.item then
    window.on_release = function()
      input.open_target(window, hit.target)
    end
  elseif hit.pane ~= window.banner and row and not row.fold and not hit.target then
    window.on_release = function()
      input.open_here(window)
    end
  end
end

local function is_in_selection(window, hit)
  local first, last = selection.lines()
  return hit.pane == window.log and api.nvim_get_current_win() == window.log.win and hit.row >= first and hit.row <= last
end

local function select_row(window, hit)
  api.nvim_set_current_win(hit.pane.win)
  api.nvim_win_set_cursor(hit.pane.win, { hit.row, 0 })
  navigation.follow(window, hit.pane)
  vim.cmd("redraw")
end

local function right_press(window)
  local hit = Pane.at(fn.getmousepos())
  if not is_own(window, hit) then
    return native("<RightMouse>")
  elseif hit.pane == window.banner or hit.area ~= "text" then
    return actions.menu(window, { kind = "repository" }, "mouse")
  end
  if not selection.is_active() then
    select_row(window, hit)
  elseif not is_in_selection(window, hit) then
    vim.cmd("normal! \27")
    select_row(window, hit)
  end
  local target = hit.target
  if target and target.kind == "labels" then
    window.menu_at = "mouse"
    return input.labels_menu(window, target.labels)
  elseif target and target.kind == "hash" then
    target = targets.commit(window, target.hash)
  end
  input.menu_here(window, "mouse", target and (target.item or target.kind == "head") and target or nil)
end

local function same_spot(one, other)
  return one and other and one.pane == other.pane and one.area == other.area
    and one.row == other.row and one.index == other.index
end

local function hover(window)
  local hit = Pane.at(fn.getmousepos())
  hit = is_own(window, hit) and hit or nil
  local before = window.hovered
  if same_spot(before, hit) then
    return
  end
  window.hovered = hit
  for _, spot in pairs({ before, hit }) do
    spot.pane:hover(spot, hit and hit.pane == spot.pane and hit or nil)
  end
end

function M.press_while_typing(window, key)
  local hit = Pane.at(fn.getmousepos())
  if key ~= "<RightMouse>" and hit and hit.pane == window.editor and hit.area == "text" then
    window.pressed = hit
    window.on_release = nil
    return native(key)
  end
  api.nvim_feedkeys(vim.keycode("<Esc>" .. key), "mi", false)
end

M.presses = { ["<LeftMouse>"] = left_press, ["<2-LeftMouse>"] = double_press, ["<RightMouse>"] = right_press }
M.motions = { ["<MouseMove>"] = hover }

for key in pairs(wheel_steps) do
  M.motions[key] = wheel
end
for _, clicks in ipairs({ "", "2-", "3-", "4-" }) do
  M.motions["<" .. clicks .. "LeftDrag>"] = drag
  M.motions["<" .. clicks .. "LeftRelease>"] = left_release
end

return M
