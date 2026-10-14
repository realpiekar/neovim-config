local helpers = require("helpers")
local equal = helpers.equal
local tests = {}

local function look(win)
  local options, info = vim.wo[win or 0], vim.fn.getwininfo(win or vim.api.nvim_get_current_win())[1]
  return { columns = info.textoff, signcolumn = options.signcolumn, rows = options.scrolloff, side = options.sidescrolloff }
end

local plain = { signcolumn = "auto", rows = 0, side = 0 }

local function without_columns(found)
  found.columns = nil
  return found
end

local function start()
  require("config.options")
  require("ui.tool_windows").setup()
  vim.cmd("silent! only! | silent! %bwipeout!")
end

tests["the first sign does not move the text"] = function()
  start()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one", "two" })
  local before = look()
  local namespace = vim.api.nvim_create_namespace("tool_windows_test")
  vim.api.nvim_buf_set_extmark(0, namespace, 0, 0, { sign_text = "┃" })
  vim.cmd.redraw()
  equal(before, look())
  equal(vim.go.signcolumn, before.signcolumn)
end

tests["help, lists, terminals and scratch windows have no margins"] = function()
  local shell = vim.o.shell
  vim.o.shell = "/bin/sh"
  for name, open in pairs({
    help = "help", quickfix = "copen", terminal = "new | terminal", scratch = "new | setlocal buftype=nofile",
  }) do
    start()
    vim.cmd(open)
    local found = without_columns(look())
    local expected = vim.tbl_extend("force", plain, name == "terminal" and { signcolumn = "no" } or {})
    vim.cmd("bwipeout!")
    equal(expected, found)
  end
  vim.o.shell = shell
end

tests["a file opened in a tool window gets the look of files back"] = function()
  start()
  local file = vim.fn.tempname()
  helpers.write(file, { "text" })
  local of_file = look()
  vim.cmd("new | setlocal buftype=nofile")
  vim.cmd.edit(file)
  equal(of_file, look())
end

tests["a file in a floating window has no margins"] = function()
  start()
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_open_win(buf, true, { relative = "editor", row = 1, col = 1, width = 20, height = 5 })
  equal(plain, without_columns(look()))
end

tests["an option chosen by the window itself stays"] = function()
  start()
  local buf = vim.api.nvim_create_buf(false, true)
  local win = vim.api.nvim_open_win(buf, true, { split = "below" })
  vim.wo[win][0].signcolumn = "no"
  vim.api.nvim_exec_autocmds("BufWinEnter", { buffer = buf })
  equal("no", vim.wo[win].signcolumn)
end

tests["a diff has no margins and gives the usual ones back"] = function()
  start()
  local diff_window = require("diff.window")
  local win = vim.api.nvim_get_current_win()
  local of_file = look()
  diff_window.style(win, {})
  equal(plain, without_columns(look()))
  diff_window.unstyle(win)
  equal(of_file, look())
  equal(-1, vim.wo[win][0].scrolloff)
end

return tests
