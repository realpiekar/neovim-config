local api, fn = vim.api, vim.fn
local selection = require("editing.selection")
local M = {}

local selection_marks = api.nvim_create_namespace("popup_selection")

local resuming_terminal

api.nvim_create_autocmd("ModeChanged", {
  group = api.nvim_create_augroup("popup_origin", {}),
  pattern = "*:t*",
  callback = function()
    resuming_terminal = nil
  end,
})

local function resuming_command(mode, win)
  if mode:find("^[it]") or mode == "niI" or mode == "nt" and resuming_terminal == win then
    return "startinsert"
  elseif mode:find("^R") or mode == "niR" then
    return "startreplace"
  elseif mode:find("^[vV\22]") then
    return "normal! gv"
  elseif mode:find("^[sS\19]") then
    return "normal! gv\7"
  end
end

local function keep_selection_visible(buf)
  local anchor, cursor = fn.getpos("v"), fn.getpos(".")
  local ends = { { anchor[2] - 1, anchor[3] - 1 }, { cursor[2] - 1, cursor[3] - 1 } }
  table.sort(ends, function(one, other)
    return one[1] < other[1] or one[1] == other[1] and one[2] < other[2]
  end)
  vim.hl.range(buf, selection_marks, "Visual", ends[1], ends[2], { regtype = fn.mode(), inclusive = true })
end

function M.remember()
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  if selection.is_active() then
    keep_selection_visible(buf)
  end
  return { win = win, buf = buf, cursor = api.nvim_win_get_cursor(win), command = resuming_command(fn.mode(1), win) }
end

function M.hide_selection(origin)
  if api.nvim_buf_is_valid(origin.buf) then
    api.nvim_buf_clear_namespace(origin.buf, selection_marks, 0, -1)
  end
end

local function types_in_terminal()
  return fn.mode() == "t" and vim.bo.buftype == "terminal"
end

function M.after_terminal_mode(action)
  if fn.mode() == "t" and not types_in_terminal() then
    api.nvim_create_autocmd("ModeChanged", { pattern = "t:*", once = true, callback = vim.schedule_wrap(action) })
  else
    action()
  end
end

function M.focus(origin)
  if api.nvim_win_is_valid(origin.win) then
    api.nvim_set_current_win(origin.win)
  end
end

function M.resume_mode(origin)
  if not origin.command or api.nvim_get_current_win() ~= origin.win or types_in_terminal() then
    return
  end
  vim.cmd(origin.command)
  if vim.bo.buftype == "terminal" then
    resuming_terminal = origin.win
  elseif vim.startswith(origin.command, "start") then
    pcall(api.nvim_win_set_cursor, origin.win, origin.cursor)
  end
end

return M
