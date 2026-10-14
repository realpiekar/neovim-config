local helpers = require("helpers")
local reload = require("config.disk.reload")
local equal = helpers.equal
local tests = {}

local function numbered(first, last)
  return vim.tbl_map(function(number)
    return "line " .. number
  end, vim.fn.range(first, last))
end

local function open()
  local file = vim.fn.tempname()
  helpers.write(file, numbered(1, 300))
  vim.cmd("silent! only! | edit " .. file)
  return file
end

local function change(file, lines)
  helpers.write(file, lines)
  vim.uv.fs_utime(file, 1, 1)
  reload.if_changed(vim.api.nvim_get_current_buf())
end

local function shown()
  return { vim.fn.getline(vim.fn.winsaveview().topline), vim.fn.getline(".") }
end

tests["text above the window can change without moving the shown lines"] = function()
  local file = open()
  vim.fn.winrestview({ topline = 100, lnum = 110, col = 3 })
  equal({ "line 100", "line 110" }, shown())
  change(file, vim.list_extend({ "new 1", "new 2" }, numbered(1, 300)))
  equal({ "line 100", "line 110" }, shown())
  equal({ 112, 3 }, vim.api.nvim_win_get_cursor(0))
  change(file, numbered(31, 300))
  equal({ "line 100", "line 110" }, shown())
end

tests["the first line stays on top when lines come before it"] = function()
  local file = open()
  vim.api.nvim_win_set_cursor(0, { 5, 0 })
  change(file, vim.list_extend({ "new" }, numbered(1, 300)))
  equal({ "new", "line 5" }, shown())
end

tests["every window with the file keeps its lines"] = function()
  local file = open()
  vim.fn.winrestview({ topline = 200, lnum = 200 })
  vim.cmd("split")
  vim.fn.winrestview({ topline = 100, lnum = 100 })
  change(file, vim.list_extend({ "new" }, numbered(1, 300)))
  equal({ "line 100", "line 100" }, shown())
  vim.cmd("wincmd j")
  equal({ "line 200", "line 200" }, shown())
end

tests["a line inside a changed block moves to the same place in the new block"] = function()
  local replaced = { 10, 4, 10, 2 }
  local inserted = { 20, 0, 19, 3 }
  local hunks = { replaced, inserted }
  local found = {}
  for _, lnum in ipairs({ 9, 10, 11, 13, 14, 20, 21 }) do
    found[#found + 1] = reload.new_line(hunks, lnum)
  end
  equal({ 9, 10, 11, 11, 12, 18, 22 }, found)
end

return tests
