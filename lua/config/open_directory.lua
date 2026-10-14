local function open_directory(path)
  vim.cmd.cd(vim.fn.fnameescape(path))
  vim.cmd("%argdelete")
  vim.cmd("silent! 0file")
  vim.cmd("silent! bwipeout #")
end

if vim.fn.argc() == 1 and vim.fn.isdirectory(vim.fn.argv(0)) == 1 then
  open_directory(vim.fn.argv(0))
end
