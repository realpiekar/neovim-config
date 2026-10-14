local ready = vim.schedule_wrap(function()
  local ready_ns = vim.uv.hrtime()
  vim.fn.writefile({ tostring(ready_ns) }, vim.env.READY_FILE)
  vim.cmd("qall!")
end)

vim.api.nvim_create_autocmd("User", { pattern = "VeryLazy", once = true, callback = ready })
vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = vim.schedule_wrap(function()
    vim.api.nvim_exec_autocmds("UIEnter", {})
  end),
})
