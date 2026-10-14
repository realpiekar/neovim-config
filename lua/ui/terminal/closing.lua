local api = vim.api
local popup = require("popup")
local shells = require("ui.terminal.shells")
local switching = require("ui.terminal.switching")
local M = {}
local just_left = {}
local dialog

function M.close_dialog()
  local closing = dialog
  dialog = nil
  if closing then
    closing.dismiss()
  end
end

local function ask(id, name, terminate, cancel)
  return popup.dialog({
    title = ("Close Terminal %d?"):format(id), text = name .. " is still running in it.", on_cancel = cancel,
    buttons = { { label = "Cancel", action = cancel }, { label = "Terminate", danger = true, action = terminate } },
  })
end

local function end_shell(id, term)
  if not term:buf_valid() then
    return
  end
  local visible = shells.on_screen(term)
  shells.forget(term.buf)
  term:close()
  if visible then
    switching.show_neighbour(id)
  end
  shells.refresh()
  switching.resume()
end

function M.close(id)
  local term = shells.find(id)
  if not term then
    return
  end
  M.close_dialog()
  local name, running = shells.process(term.buf)
  if not running then
    return end_shell(id, term)
  end
  local this = { id = id }
  dialog = this
  this.dismiss = ask(id, name, function()
    dialog = nil
    end_shell(id, term)
  end, function()
    if dialog == this then
      dialog = nil
    end
    if not dialog and term:buf_valid() and shells.on_screen(term) then
      switching.show(id)
    end
  end)
end

local function on_window_closed(args)
  if shells.registered_id(args.buf) and tonumber(args.match) == api.nvim_get_current_win() then
    just_left[args.buf] = true
    vim.schedule(function()
      just_left[args.buf] = nil
    end)
  end
end

local function restore_shown()
  local term = shells.shown()
  if term then
    vim.schedule(function()
      if term:buf_valid() and shells.on_screen(term) then
        switching.show(shells.id_of(term))
      end
    end)
  end
end

local function on_shell_exit(args)
  local id = shells.registered_id(args.buf)
  if not id then
    if vim.bo[args.buf].filetype == "snacks_terminal" then
      restore_shown()
    end
    return
  end
  local asked = dialog and dialog.id == id
  local focused = asked or just_left[args.buf] or api.nvim_get_current_buf() == args.buf
  vim.schedule(function()
    local term = shells.find(id)
    if term and term.buf == args.buf then
      term:close()
    end
    if asked then
      M.close_dialog()
    end
    if focused then
      switching.show_neighbour(id)
    end
    shells.refresh()
    vim.cmd.checktime()
  end)
end

local function on_wipeout(args)
  if shells.registered_id(args.buf) then
    vim.schedule(function()
      shells.forget(args.buf)
      shells.refresh()
    end)
  end
end

function M.setup()
  api.nvim_create_autocmd("TermClose", { callback = on_shell_exit })
  api.nvim_create_autocmd("WinClosed", { callback = on_window_closed })
  api.nvim_create_autocmd("BufWipeout", { callback = on_wipeout })
end

return M
