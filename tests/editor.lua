local helpers = require("helpers")
local with_values = require("replacing").with_values

local api = vim.api
local M = {}

function M.close_everything()
  vim.cmd("silent! tabonly! | silent! only!")
  vim.cmd("enew!")
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if buf ~= api.nvim_get_current_buf() then
      api.nvim_buf_delete(buf, { force = true })
    end
  end
end

function M.edit(path)
  M.close_everything()
  vim.cmd.edit(vim.fn.fnameescape(path))
  return api.nvim_get_current_buf()
end

function M.in_folder(folder, action)
  M.close_everything()
  local before = vim.fn.getcwd()
  vim.cmd.cd(vim.fn.fnameescape(folder))
  local ok, problem = xpcall(action, debug.traceback)
  M.close_everything()
  vim.cmd.cd(vim.fn.fnameescape(before))
  assert(ok, problem)
end

function M.with_messages(run)
  local messages = {}
  local function keep(message)
    table.insert(messages, message)
  end
  with_values(vim, { notify = keep }, function()
    with_values(api, { nvim_echo = function() end }, function()
      run(messages)
    end)
  end)
  return messages
end

function M.press(keys)
  require("config.options")
  require("config.git_keymaps")
  helpers.press(keys)
end

function M.wait_for(what, condition)
  assert(vim.wait(20000, condition, 10), "no " .. what)
end

return M
