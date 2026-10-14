local cursor_margin = require("ui.cursor_margin")
local signs = require("diff.signs")
local split = require("diff.split")

local pressed = {}

local function scroll(key)
  return function()
    local hovered, current = vim.fn.getmousepos().winid, vim.api.nvim_get_current_win()
    if hovered ~= current and split.side(hovered) and split.side(current) then
      vim.api.nvim_set_current_win(hovered)
    end
    vim.api.nvim_feedkeys(vim.keycode(key), "n", false)
  end
end

local function select_text(key)
  return function()
    local win = vim.fn.getmousepos().winid
    local filetype = win ~= 0 and vim.bo[vim.api.nvim_win_get_buf(win)].filetype
    return (filetype == "change-list" or filetype == "snacks_picker_list") and "" or key
  end
end

local function is_closed_fold(pos)
  if pos.winid == 0 or pos.line == 0 or pos.wincol <= vim.fn.getwininfo(pos.winid)[1].textoff
    or vim.bo[vim.api.nvim_win_get_buf(pos.winid)].filetype == "change-list" then
    return false
  end
  return vim.api.nvim_win_call(pos.winid, function()
    return vim.fn.foldclosed(pos.line) ~= -1
  end)
end

local function open_fold(pos)
  cursor_margin.release()
  vim.api.nvim_set_current_win(pos.winid)
  vim.api.nvim_win_set_cursor(pos.winid, { pos.line, 0 })
  vim.cmd("normal! zo")
end

local function press()
  local pos = vim.fn.getmousepos()
  local in_menu = vim.fn.pumvisible() == 1
  local on_sign = not in_menu and signs.sign_at(pos)
  local on_fold = not in_menu and not on_sign and is_closed_fold(pos)
  pressed = { sign_line = on_sign and pos.line or nil, on_fold = on_fold }
  if not on_fold then
    return "<LeftMouse>"
  end
  vim.schedule(function()
    open_fold(pos)
  end)
  return ""
end

local function release()
  local on_sign, on_fold = pressed.sign_line == vim.fn.line("."), pressed.on_fold
  pressed = {}
  if on_sign then
    signs.preview()
  elseif not on_fold then
    vim.api.nvim_feedkeys(vim.keycode("<LeftRelease>"), "n", false)
  end
end

for _, key in ipairs({ "<ScrollWheelUp>", "<ScrollWheelDown>" }) do
  vim.keymap.set("n", key, scroll(key), { desc = "Scroll, focusing the diff side under the mouse" })
end
for _, key in ipairs({ "<2-LeftMouse>", "<2-LeftRelease>", "<3-LeftMouse>", "<3-LeftRelease>" }) do
  vim.keymap.set("n", key, select_text(key), { expr = true, desc = "Select text, ignored in file lists" })
end
vim.keymap.set("n", "<LeftMouse>", press, { expr = true, desc = "Click, opening a closed fold" })
vim.keymap.set("n", "<LeftRelease>", release, { desc = "Release, previewing a hunk after a click on its sign" })
