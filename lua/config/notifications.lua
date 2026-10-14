local api = vim.api
local M = {}

local namespace = api.nvim_create_namespace("notifications")
local group = api.nvim_create_augroup("notifications", {})
local modes_with_name_on_screen = "^[vV\22sS\19iRt]"

local function current_mode()
  return api.nvim_get_mode().mode
end

local function has_name_on_screen(mode)
  return mode:find(modes_with_name_on_screen) ~= nil
end

local function show_mode_again()
  vim.on_key(nil, namespace)
  api.nvim_clear_autocmds({ group = group })
  vim.o.showmode = true
  if has_name_on_screen(current_mode()) then
    vim.cmd.echo()
  end
end

local function keep_visible_until_mode_changes()
  local mode = current_mode()
  if not vim.o.showmode or not has_name_on_screen(mode) then
    return
  end
  vim.o.showmode = false
  api.nvim_create_autocmd("ModeChanged", { group = group, callback = show_mode_again })
  vim.on_key(function()
    vim.schedule(function()
      if #api.nvim_get_autocmds({ group = group }) > 0 and current_mode() ~= mode then
        show_mode_again()
      end
    end)
  end, namespace)
end

function M.setup()
  local notify = vim.notify
  vim.notify = function(...)
    if not vim.in_fast_event() then
      keep_visible_until_mode_changes()
    end
    return notify(...)
  end
end

return M
