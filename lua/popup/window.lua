local api, fn = vim.api, vim.fn
local canvas = require("popup.canvas")
local origins = require("popup.origin")
local queue = require("popup.queue")
local M = {}

local function input_window(popup)
  return (popup.field or popup).win
end

function M.scroll(popup, step)
  popup.top = popup.top + step
  canvas.draw(popup)
end

function M.hover(popup)
  local target = canvas.under_pointer(popup)
  if target == popup.hovered then
    return
  end
  popup.hovered = target
  if popup.point then
    popup:point(target)
  end
  canvas.draw(popup)
end

local function leave_windows(popup)
  local focused = api.nvim_get_current_win() == input_window(popup)
  for _, pane in pairs({ popup, popup.field }) do
    if api.nvim_win_is_valid(pane.win) then
      api.nvim_win_close(pane.win, true)
    end
  end
  origins.hide_selection(popup.origin)
  if focused then
    origins.focus(popup.origin)
  end
  return focused
end

local function finish(popup, action)
  local focused = leave_windows(popup)
  if focused and (popup.resumes_mode or not action) then
    origins.resume_mode(popup.origin)
  end
  action = action or popup.on_cancel or function() end
  if popup.blocks then
    action()
  else
    vim.schedule(action)
    queue.finished()
  end
end

function M.close(popup, action)
  if popup.closed then
    return
  end
  popup.closed = true
  if not popup.group then
    return vim.schedule(popup.on_cancel or function() end)
  end
  api.nvim_del_augroup_by_id(popup.group)
  for name, value in pairs(popup.options) do
    vim.o[name] = value
  end
  if popup.field then
    vim.cmd.stopinsert()
    vim.schedule(function()
      finish(popup, action)
    end)
  else
    finish(popup, action)
  end
end

local function set_options(popup)
  local options = {
    mousemoveevent = true, ruler = false, guicursor = not popup.field and "a:PopupNoCursor" or nil,
    selection = popup.selected_text and "exclusive" or nil,
  }
  popup.options = {}
  for name, value in pairs(options) do
    popup.options[name] = vim.o[name]
    vim.o[name] = value
  end
end

local function watch(popup)
  popup.group = api.nvim_create_augroup("popup/" .. popup.buf, {})
  api.nvim_create_autocmd("WinLeave", {
    group = popup.group,
    buffer = api.nvim_win_get_buf(input_window(popup)),
    callback = vim.schedule_wrap(function()
      if api.nvim_get_current_win() ~= input_window(popup) then
        M.close(popup)
      end
    end),
  })
  api.nvim_create_autocmd("VimResized", {
    group = popup.group,
    callback = vim.schedule_wrap(function()
      if not popup.closed then
        canvas.draw(popup)
      end
    end),
  })
end

local function show_popup(popup)
  popup.origin = origins.remember()
  if popup.place then
    popup:place()
  end
  popup.buf = canvas.scratch_buffer()
  popup:bind()
  canvas.draw(popup)
  watch(popup)
  set_options(popup)
  if popup.selected then
    popup.hovered = canvas.under_pointer(popup)
  else
    M.hover(popup)
  end
  if popup.field then
    origins.after_terminal_mode(function()
      if not popup.closed then
        popup:start_typing()
      end
    end)
  elseif fn.mode(1) ~= "n" then
    vim.cmd.stopinsert()
  end
end

local function wait_for_answer(popup)
  queue.close_active()
  show_popup(popup)
  while not popup.closed do
    vim.cmd.redraw()
    local pressed, key = pcall(fn.getcharstr)
    local mapping = pressed and fn.maparg(fn.keytrans(key), "n", false, true) or {}
    if mapping.callback then
      mapping.callback()
    elseif not pressed then
      M.close(popup)
    end
  end
  vim.cmd.redraw()
end

function M.open(popup)
  if popup.blocks then
    return wait_for_answer(popup)
  end
  queue.open({
    waits_for_answer = popup.waits_for_answer,
    show = function()
      if popup.closed then
        queue.finished()
      else
        show_popup(popup)
      end
    end,
    close = function()
      M.close(popup)
    end,
  })
end

return M
