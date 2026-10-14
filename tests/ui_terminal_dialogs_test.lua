local child_editor = require("child_editor")
local equal = require("helpers").equal
local tests = {}

local snacks_folder = vim.fn.stdpath("data") .. "/lazy/snacks.nvim"

local function run(action)
  assert(vim.uv.fs_stat(snacks_folder), "snacks.nvim is not installed")
  child_editor.with_screen({}, function(editor)
    editor:run([[
      vim.opt.rtp:append(...)
      vim.o.shell = "/bin/sh"
      vim.env.PS1, vim.env.ENV = "$ ", ""
      require("snacks").setup({})
      local terminal = require("ui.terminal")
      terminal.setup()
      require("popup.queue").on_all_closed = terminal.resume
      terminal.new()
    ]], snacks_folder)
    editor:wait_for_mode("t")
    editor:type("sleep 100<CR>")
    editor:wait_for("running program", function()
      return editor:run("return (require('ui.terminal.shells').process(vim.api.nvim_get_current_buf()))") == "sleep"
    end)
    action(editor)
  end)
end

local function terminal_count(editor)
  return editor:run("return #require('ui.terminal.shells').list()")
end

tests["a terminal with a running program closes only when told to"] = function()
  run(function(editor)
    editor:run("require('ui.terminal.closing').close(1)")
    editor:wait_for_text("sleep is still running in it.")
    editor:type("<CR>")
    editor:wait_for_mode("t")
    equal(1, terminal_count(editor))
    editor:run("require('ui.terminal.closing').close(1)")
    editor:wait_for_text("Terminate")
    editor:type("t")
    editor:wait_for("closed terminal", function()
      return terminal_count(editor) == 0
    end)
    editor:wait_for_mode("n")
  end)
end

tests["the question about a terminal goes away with its shell"] = function()
  run(function(editor)
    editor:run("require('ui.terminal.closing').close(1)")
    editor:wait_for_text("Terminate")
    editor:run("vim.fn.jobstop(vim.bo[require('ui.terminal.shells').find(1).buf].channel)")
    editor:wait_for("closed windows", function()
      return editor:run("return #vim.api.nvim_list_wins()") == 1
    end)
    editor:wait_for_mode("n")
    equal(0, terminal_count(editor))
  end)
end

tests["leaving Neovim asks about the running programs"] = function()
  run(function(editor)
    editor:type("<C-\\><C-n>:qall<CR>")
    editor:wait_for_text("Terminal 1: sleep")
    editor:type("<CR>")
    editor:wait_for("closed dialog", function()
      return not editor:screen():find("Terminal 1: sleep", 1, true)
    end)
    equal(1, terminal_count(editor))
    editor:type(":qall<CR>")
    editor:wait_for_text("Terminal 1: sleep")
    editor:type_last("t")
    editor:wait_for("end of Neovim", function()
      return not pcall(editor.mode, editor)
    end)
  end)
end

tests["a file name printed by a program offers the files with that name"] = function()
  local folder = vim.fn.tempname()
  for _, name in ipairs({ "/one", "/two" }) do
    vim.fn.mkdir(folder .. name, "p")
  end
  vim.system({ "git", "init", "-q", folder }):wait()
  vim.fn.writefile({ "first" }, folder .. "/one/same.txt")
  vim.fn.writefile({ "second" }, folder .. "/two/same.txt")
  child_editor.with_screen({ "see same.txt" }, function(editor)
    editor:run([[
      local snacks_folder, folder = ...
      vim.opt.rtp:append(snacks_folder)
      require("snacks").setup({})
      require("popup.vim_ui").setup()
      vim.cmd.cd(folder)
      vim.fn.cursor(1, 6)
      require("ui.terminal_links").open_under_cursor()
    ]], snacks_folder, folder)
    editor:wait_for_text("two/same.txt")
    editor:type("2")
    editor:wait_for("opened file", function()
      return vim.deep_equal({ "second" }, editor:lines())
    end)
  end)
  vim.fs.rm(folder, { recursive = true })
end

return tests
