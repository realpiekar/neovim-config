local editor = require("editor")
local helpers = require("helpers")
local path = require("ui.status_line.path")
local window_name = require("ui.status_line.window_name")
local api, equal = vim.api, helpers.equal
local tests = {}

vim.cmd("filetype plugin on")
vim.o.swapfile = false

local function project_with(name)
  local root = helpers.empty_repo()
  helpers.write(root .. "/" .. name, { "word" })
  return root
end

local function shown()
  local name = window_name.of(api.nvim_get_current_win())
  local marks = (name.is_modified and " ●" or "") .. (name.note and " " .. name.note or "")
  return (name.directory or "") .. name.name .. marks
end

tests["the name is relative to the project, also from its subfolder"] = function()
  local root = project_with("src/app/main.lua")
  for _, folder in ipairs({ root, root .. "/src" }) do
    editor.in_folder(folder, function()
      vim.cmd.edit(root .. "/src/app/main.lua")
      equal("src/app/main.lua", shown())
    end)
  end
end

tests["a file outside the project has its whole path"] = function()
  local outside = project_with("note.txt")
  editor.in_folder(project_with("main.lua"), function()
    vim.cmd.edit(outside .. "/note.txt")
    equal(vim.fn.fnamemodify(outside, ":~") .. "/note.txt", shown())
  end)
end

tests["a long path loses folders from its middle, never its name"] = function()
  local function shortened(room)
    return table.concat({ path.shorten("src/main/scala/com/", "Order.scala", room) })
  end
  equal("src/main/scala/com/Order.scala", shortened(30))
  equal("src/…/scala/com/Order.scala", shortened(29))
  equal("src/…/com/Order.scala", shortened(26))
  equal("src/…/Order.scala", shortened(20))
  equal("…/Order.scala", shortened(16))
  equal("Order.scala", shortened(12))
  equal("Orde…cala", shortened(9))
  equal("/usr/…/a.h", table.concat({ path.shorten("/usr/local/include/", "a.h", 10) }))
end

tests["unsaved and read-only files are marked"] = function()
  editor.in_folder(project_with("a.txt"), function()
    equal("Untitled", shown())
    api.nvim_buf_set_lines(0, 0, -1, false, { "one" })
    equal("Untitled ●", shown())
    vim.cmd("edit! a.txt")
    equal("a.txt", shown())
    vim.bo.modified, vim.bo.modifiable = true, false
    equal("a.txt ● read-only", shown())
    vim.bo.modified, vim.bo.modifiable, vim.bo.readonly = false, true, true
    equal("a.txt read-only", shown())
  end)
end

tests["windows without a file have a clear label"] = function()
  editor.in_folder(project_with("a.txt"), function()
    local labels = {}
    vim.fn.setqflist({}, " ", { title = ":vimgrep one", items = { { text = "one" } } })
    vim.fn.setloclist(0, {}, " ", { items = { { text = "two" } } })
    vim.fn.setloclist(0, {}, "a", { title = "" })
    for _, command in ipairs({
      "copen", "cclose | lopen", "lclose | help options",
      "helpclose | terminal true", "enew! | file " .. vim.fn.fnameescape(require("ui.scratch").config.root .. "/a.md"),
      "enew | setlocal buftype=nofile filetype=snacks_layout_box", "enew | setlocal buftype=nofile filetype=change-list",
    }) do
      vim.cmd(command)
      labels[#labels + 1] = shown()
    end
    equal({
      "Quickfix: vimgrep one", "Location list", "Help: options", "Terminal", "Scratch file", "Explorer", "Changed files",
    }, labels)
  end)
end

tests["the preview and an old version of a file are named after it"] = function()
  local root = project_with("docs/a.md")
  editor.in_folder(root, function()
    vim.cmd.edit("docs/a.md")
    local source = api.nvim_get_current_buf()
    vim.cmd.enew()
    vim.bo.buftype, vim.b.markdown_source = "nofile", source
    equal("docs/a.md preview", shown())
    vim.b.markdown_source = nil
    api.nvim_buf_set_name(0, ("changes://%s/.git//%s:docs/a.md"):format(root, ("ab"):rep(20)))
    equal("docs/a.md @ abababab", shown())
  end)
end

return tests
