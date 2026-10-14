local fzf_window = require("fzf_window")
local helpers = require("helpers")
local samples = require("replace_samples")

local tests = {}

local longest_wait_ms = 60000

local function open_editor(files)
  local folder = samples.project(files)
  local editor = fzf_window.open(folder, vim.fn.tempname(), [[
    vim.opt.runtimepath:append(vim.fn.stdpath("data") .. "/lazy/mini.icons")
    require("mini.icons").setup()
    require("mini.icons").mock_nvim_web_devicons()
    vim.g.mapleader = " "
    require("config.options")
    require("config.keymaps")
    vim.o.clipboard = ""
    vim.cmd.edit("a.lua")
    function screen_text()
      local rows = {}
      for row = 1, vim.o.lines do
        local cells = {}
        for column = 1, vim.o.columns do
          cells[column] = vim.fn.screenstring(row, column)
        end
        rows[row] = table.concat(cells)
      end
      return table.concat(rows, "\n")
    end
  ]])
  vim.rpcrequest(editor.channel, "nvim_ui_attach", 120, 40, { rgb = true })
  return editor, folder
end

local function wait_for(editor, texts)
  local shown
  local found = vim.wait(longest_wait_ms, function()
    shown = editor:run("return screen_text()")
    return vim.iter(texts):all(function(text)
      return shown:find(text, 1, true) ~= nil
    end)
  end, 50)
  assert(found, ("no %s in\n%s"):format(table.concat(texts, ", "), shown))
end

local function wait_until_gone(editor, text)
  assert(vim.wait(longest_wait_ms, function()
    return not editor:run("return screen_text()"):find(text, 1, true)
  end, 50), text .. " is still shown")
end

local function answer(editor, text)
  assert(vim.wait(longest_wait_ms, function()
    return vim.list_contains({ "c", "i" }, editor:run("return vim.fn.mode()"))
  end, 50), "no question about the replacement")
  editor:type(text .. "<CR>")
end

tests["the word under the cursor is replaced in the project after the preview"] = function()
  local editor, folder = open_editor({
    ["a.lua"] = "local offset = 1\nreturn offset, offsets\n", ["src/b.js"] = "use(offset)\r\n",
  })
  editor:type("w<Space>sr")
  wait_for(editor, { "Replace in Files", "> offset", "3 matches in 2 files", "Enter Replace with" })
  editor:type("<CR>")
  answer(editor, "shift")
  wait_for(editor, { "offset → shift", "3 changes in 2 files", "use(shift)" })
  helpers.equal("use(offset)\r\n", samples.read_bytes(folder .. "/src/b.js"))
  editor:type("x")
  wait_for(editor, { "2 changes in 1 file, 1 rejected", "rejected" })
  editor:type("<C-s>")
  wait_for(editor, { "Replaced 2 changes in 1 file", "local shift = 1" })
  helpers.equal("local shift = 1\nreturn shift, offsets\n", samples.read_bytes(folder .. "/a.lua"))
  helpers.equal("use(offset)\r\n", samples.read_bytes(folder .. "/src/b.js"))
  editor:type("<Space>sr")
  wait_for(editor, { "> shift", "2 matches in 1 file", "^Z Undo last" })
  editor:type("<C-z>")
  wait_for(editor, { "Took back 2 changes in 1 file", "local offset = 1" })
  helpers.equal("local offset = 1\nreturn offset, offsets\n", samples.read_bytes(folder .. "/a.lua"))
  fzf_window.quit(editor)
end

tests["the selection is the text to replace, with its case and without whole words"] = function()
  local editor = open_editor({ ["a.lua"] = "Set(a) set(a) Set(a)b\n" })
  editor:type("v5l<Space>sr")
  wait_for(editor, { "> Set(a)", "1 match in 1 file" })
  editor:type("<CR>")
  answer(editor, "")
  wait_for(editor, { "2 changes in 1 file", " set(a) b" })
  editor:type("q")
  wait_for(editor, { "Set(a) set(a) Set(a)b" })
  fzf_window.quit(editor)
end

tests["without ast-grep the message says what to install"] = function()
  local editor = open_editor({ ["a.lua"] = "one\n" })
  editor:run("local executable = vim.fn.executable vim.fn.executable = function(name) return name == 'ast-grep' and 0 or executable(name) end")
  editor:type("<Space>sr")
  wait_for(editor, { "1 match in 1 file", "^S Structural" })
  editor:type("<C-s>")
  wait_for(editor, { "brew install ast-grep" })
  fzf_window.quit(editor)
end

tests["files that cannot be changed are listed before the preview and after the replacement"] = function()
  local editor, folder = open_editor({ ["a.lua"] = "old\n", ["b.lua"] = "old\n", ["locked.lua"] = "old\n" })
  vim.uv.fs_chmod(folder .. "/locked.lua", tonumber("444", 8))
  editor:type("<Space>sr")
  wait_for(editor, { "3 matches in 3 files" })
  editor:type("<CR>")
  answer(editor, "new")
  wait_for(editor, { "Some files will not be changed", "locked.lua (read-only)", "2 changes in 2 files" })
  editor:type("<CR>")
  wait_until_gone(editor, "Some files")
  samples.write_bytes(folder .. "/b.lua", "old, but different\n")
  editor:type("<C-s>")
  wait_for(editor, { "Replaced 1 change in 1 file", "b.lua (changed in the meantime)", "To undo: <Space>sr, then Ctrl+Z" })
  editor:type("<CR>")
  wait_until_gone(editor, "Replaced")
  helpers.equal({ "new\n", "old, but different\n" }, {
    samples.read_bytes(folder .. "/a.lua"), samples.read_bytes(folder .. "/b.lua"),
  })
  fzf_window.quit(editor)
end

return tests
