local child_editor = require("child_editor")
local helpers = require("helpers")
local equal = helpers.equal
local tests = {}

local function run(paths, action)
  local snacks_folder = vim.fn.stdpath("data") .. "/lazy/snacks.nvim"
  assert(vim.uv.fs_stat(snacks_folder), "snacks.nvim is not installed")
  local folder = vim.fn.tempname()
  for _, path in ipairs(paths) do
    helpers.write(folder .. "/" .. path, { path })
  end
  child_editor.with_screen({}, function(editor)
    editor:run([[
      local snacks_folder, folder = ...
      vim.opt.rtp:append(snacks_folder)
      vim.cmd.cd(folder)
      require("snacks").setup({
        explorer = { trash = false },
        picker = { sources = { explorer = require("ui.explorer").source(function() end) } },
      })
      require("ui.explorer.files").setup()
      Snacks.explorer()
    ]], snacks_folder, folder)
    editor:wait_for_text(vim.fs.basename(paths[1]))
    action(editor, vim.uv.fs_realpath(folder))
  end)
end

local function go_to(editor, name)
  editor:wait_for(name .. " in the explorer", function()
    return editor:run([[
      local picker = Snacks.picker.get({ source = "explorer" })[1]
      for index = 1, picker.list:count() do
        local item = picker.list:get(index)
        if vim.fs.basename(item.file) == ... then
          picker.list:view(index)
          return true
        end
      end
      return false
    ]], name)
  end)
end

local function files_in(folder)
  local found = {}
  for name, kind in vim.fs.dir(folder, { depth = math.huge }) do
    table.insert(found, kind == "directory" and name .. "/" or name)
  end
  table.sort(found)
  return found
end

local function wait_for_files(editor, folder, expected)
  vim.wait(2000, function()
    return vim.deep_equal(expected, files_in(folder))
  end, 10)
  equal(expected, files_in(folder))
end

tests["a new name is checked before the file or folder is made"] = function()
  run({ "one.lua" }, function(editor, folder)
    go_to(editor, "one.lua")
    editor:type("a")
    editor:wait_for_text("New File")
    editor:type("one.lua")
    editor:wait_for_text("one.lua already exists")
    editor:type("<CR><C-u>sub/two.lua<CR>")
    wait_for_files(editor, folder, { "one.lua", "sub/", "sub/two.lua" })
    go_to(editor, "one.lua")
    editor:type("a")
    editor:wait_for_text("New File")
    editor:type("empty/<CR>")
    wait_for_files(editor, folder, { "empty/", "one.lua", "sub/", "sub/two.lua" })
  end)
end

tests["renaming and copying start with the name of the file"] = function()
  run({ "one.test.lua" }, function(editor, folder)
    go_to(editor, "one.test.lua")
    editor:type("r")
    editor:wait_for_text("Rename one.test.lua")
    editor:wait_for_mode("s")
    editor:type("two<CR>")
    wait_for_files(editor, folder, { "two.lua" })
    go_to(editor, "two.lua")
    editor:type("c")
    editor:wait_for_text("Copy two.lua")
    editor:wait_for_mode("s")
    editor:type("<Right>_copy<CR>")
    wait_for_files(editor, folder, { "two.lua", "two_copy.lua" })
    editor:wait_for("copied text", function()
      return vim.deep_equal({ "one.test.lua" }, vim.fn.readfile(folder .. "/two_copy.lua"))
    end)
  end)
end

tests["deleting waits for its own letter and Enter cancels"] = function()
  run({ "one.lua", "two.lua" }, function(editor, folder)
    go_to(editor, "one.lua")
    for _, keys in ipairs({ "<CR>", "d<Esc>" }) do
      editor:type("d")
      editor:wait_for_text("Delete one.lua?")
      editor:type(keys)
      editor:wait_for("closed dialog", function()
        return not editor:screen():find("Delete one.lua?", 1, true)
      end)
    end
    equal({ "one.lua", "two.lua" }, files_in(folder))
    editor:type("d")
    editor:wait_for_text("Permanently Delete")
    editor:type("p")
    wait_for_files(editor, folder, { "two.lua" })
  end)
end

tests["the selected files move to the current folder after a question"] = function()
  run({ "one.lua", "sub/two.lua" }, function(editor, folder)
    go_to(editor, "one.lua")
    editor:run("local picker = Snacks.picker.get({ source = 'explorer' })[1] picker.list:select()")
    go_to(editor, "sub")
    editor:type("m")
    editor:wait_for_text("Move one.lua to sub?")
    editor:type("<CR>")
    wait_for_files(editor, folder, { "sub/", "sub/one.lua", "sub/two.lua" })
  end)
end

return tests
