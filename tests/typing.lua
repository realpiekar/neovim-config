local api = vim.api
local M = {}

vim.cmd("filetype plugin indent on")
vim.g.mapleader = " "
vim.o.shiftwidth, vim.o.tabstop, vim.o.expandtab = 4, 4, true
vim.o.showmode, vim.o.report = false, 1000
vim.ui_attach(api.nvim_create_namespace("typing"), { ext_cmdline = true }, function() end)

function M.press(keys)
  local feed_keys = ("feedkeys(%s, 'mtx')"):format(vim.fn.string(vim.keycode(keys)))
  vim.cmd.call({ feed_keys, mods = { silent = true } })
end

function M.lines()
  return api.nvim_buf_get_lines(0, 0, -1, false)
end

local function start_highlighting(filetype)
  vim.bo.filetype = filetype
  if vim.treesitter.language.add(filetype) then
    vim.treesitter.start()
    vim.treesitter.get_parser():parse()
  end
end

function M.open(lines, cursor, filetype)
  vim.cmd("enew!")
  vim.bo.undolevels = -1
  api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.undolevels = vim.go.undolevels
  if filetype then
    start_highlighting(filetype)
  end
  api.nvim_win_set_cursor(0, cursor or { 1, 0 })
end

local function with_free_cursor(action)
  local virtualedit = vim.o.virtualedit
  vim.o.virtualedit = "onemore"
  local ok, problem = pcall(action)
  vim.o.virtualedit = virtualedit
  assert(ok, problem)
end

function M.check(filetype, cases)
  for _, case in ipairs(cases) do
    local before, keys, after = unpack(case)
    local above = vim.split(before:match("^[^|]*"), "\n")
    local lines = vim.split((before:gsub("|", "", 1)), "\n")
    with_free_cursor(function()
      M.open(lines, { #above, #above[#above] }, filetype)
      M.press(keys)
    end)
    local got = table.concat(M.lines(), "\n")
    assert(got == after, ("%s in %s\nexpected %q\ngot      %q"):format(keys, before, after, got))
  end
end

return M
