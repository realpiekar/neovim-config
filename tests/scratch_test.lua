local helpers = require("helpers")
local scratch = require("ui.scratch")
local api = vim.api
local tests = {}

local function open_buffer(filetype)
  vim.cmd.enew({ bang = true })
  vim.bo.filetype = filetype
  return api.nvim_get_current_buf()
end

local function open_scratch_window()
  local buf = api.nvim_create_buf(false, false)
  api.nvim_buf_set_name(buf, ("%s/%d.lua"):format(scratch.config.root, buf))
  return api.nvim_open_win(buf, true, { relative = "editor", row = 1, col = 1, width = 20, height = 5 })
end

local function opened_by_toggle()
  local previous, opened = package.loaded.snacks, nil
  package.loaded.snacks = { scratch = function(options)
    opened = options
  end }
  local ok, problem = pcall(scratch.toggle)
  package.loaded.snacks = previous
  assert(ok, problem)
  return opened
end

local function listed(name, lines, count)
  local path = vim.fn.tempname() .. name
  helpers.write(path, lines)
  return { file = path, item = { ft = "lua", icon = "L", icon_hl = "Title", cwd = "/project", count = count } }
end

tests["a scratch file has the type of the current buffer"] = function()
  helpers.equal("python", scratch.filetype(open_buffer("python")))
end

tests["a scratch file is Markdown when the buffer has no type or is not a file"] = function()
  helpers.equal("markdown", scratch.filetype(open_buffer("")))
  local buf = open_buffer("lua")
  vim.bo[buf].buftype = "nofile"
  helpers.equal("markdown", scratch.filetype(buf))
  vim.cmd.bwipeout()
end

tests["a scratch file next to a big file has the type behind it"] = function()
  local buf = open_buffer("bigfile")
  vim.b[buf].big_file_language = "sql"
  helpers.equal("sql", scratch.filetype(buf))
end

tests["the key opens a scratch file and closes it from inside and from outside"] = function()
  open_buffer("python")
  helpers.equal({ ft = "python" }, opened_by_toggle())
  local editor = api.nvim_get_current_win()
  local inside = open_scratch_window()
  helpers.equal(nil, opened_by_toggle())
  assert(not api.nvim_win_is_valid(inside))
  local outside = open_scratch_window()
  api.nvim_set_current_win(editor)
  helpers.equal(nil, opened_by_toggle())
  assert(not api.nvim_win_is_valid(outside) and api.nvim_get_current_win() == editor)
end

tests["scratch files live in the data directory of nvim"] = function()
  helpers.equal(vim.fn.stdpath("data") .. "/scratch", scratch.config.root)
end

tests["the list leaves out scratch files without text"] = function()
  helpers.equal(true, scratch.source.transform(listed("full.lua", { "return 1" }, 1)))
  helpers.equal(false, scratch.source.transform(listed("empty.lua", {}, 1)))
end

tests["the list is searched and shown by type, number and project"] = function()
  local item = listed("shown.lua", { "return 1" }, 2)
  scratch.source.transform(item)
  helpers.equal("lua /project", item.text)
  helpers.equal({ { "L  ", "Title" }, { "lua 2           " }, { "/project", "SnacksPickerDir" } }, scratch.source.format(item))
end

tests["deleting a scratch file forgets its text in the open buffer too"] = function()
  local item = listed("deleted.lua", { "return 1" }, 1)
  vim.fn.bufload(vim.fn.bufadd(item.file))
  local module, deleted = "snacks.picker.source.scratch", nil
  local previous = package.loaded[module]
  package.loaded[module] = { actions = { scratch_delete = function(_, asked)
    deleted = asked
  end } }
  local ok, problem = pcall(scratch.source.actions.scratch_delete, {}, item)
  package.loaded[module] = previous
  assert(ok, problem)
  helpers.equal(item, deleted)
  helpers.equal(0, vim.fn.bufexists(item.file))
end

return tests
