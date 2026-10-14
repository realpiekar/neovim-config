local api, fn = vim.api, vim.fn
local M = {}

local native = { select = vim.ui.select, input = vim.ui.input }
local quitting = false

local function on_quit()
  quitting = true
  api.nvim_create_autocmd("SafeState", {
    once = true,
    callback = function()
      quitting = false
    end,
  })
end

local function is_leaving()
  return quitting or vim.v.exiting ~= vim.NIL
end

local function can_open_window()
  return fn.getcmdwintype() == "" and #api.nvim_list_uis() > 0
end

function M.select(items, opts, on_choice)
  vim.validate("items", items, "table")
  vim.validate("on_choice", on_choice, "function")
  if can_open_window() then
    require("popup.vim_ui.select").ask(items, opts or {}, on_choice, is_leaving())
  else
    native.select(items, opts or {}, on_choice)
  end
end

function M.input(opts, on_confirm)
  vim.validate("opts", opts, "table", true)
  vim.validate("on_confirm", on_confirm, "function")
  if can_open_window() and not is_leaving() then
    require("popup.vim_ui.input").ask(opts or {}, on_confirm)
  else
    native.input(opts, on_confirm)
  end
end

function M.setup()
  vim.ui.select, vim.ui.input = M.select, M.input
  api.nvim_create_autocmd("ExitPre", { callback = on_quit })
end

return M
