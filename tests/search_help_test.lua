local fzf_window = require("fzf_window")
local helpers = require("helpers")
local tests = {}

local own_keys = {
  "ctrl-a", "ctrl-b", "ctrl-e", "ctrl-f", "ctrl-u", "ctrl-z", "enter", "esc", "f1", "f2", "f4", "f5", "f6",
  "shift-down", "shift-up",
}

local function windows_of(project)
  return {
    { open = "require('ui.search.everywhere').open()", shown = "Files", names = { "file-edit-or-qf", "close-buffer" } },
    { open = "require('ui.search.text').live_grep()", shown = "Find in Files", names = { "file-edit-or-qf", "search-scope" } },
    { open = "require('fzf-lua').command_history()", shown = "Command history", names = { "exec-cmd", "delete" } },
    { open = "require('fzf-lua').marks()", shown = "Marks", names = { "goto-mark", "mark-del" } },
    { open = "require('fzf-lua').highlights()", shown = "Highlight", names = { "toggle-preview-cw" } },
    { open = ("require('config.git').history(nil, %q)"):format(project .. "/docs/notes.md"), shown = "Git Commits",
      names = { "open-commit", "copy-commit-hash" } },
  }
end

local function count_windows(editor)
  return editor:run("return #vim.api.nvim_tabpage_list_wins(0)")
end

local function read_help(editor)
  local without_help, pages = count_windows(editor), {}
  editor:type("<F1>")
  while count_windows(editor) > without_help do
    pages[#pages + 1] = editor:screen()
    assert(#pages < 9, "the help does not close")
    editor:type("<F1>")
  end
  return table.concat(pages, "\n")
end

local function missing_in(text, words)
  return vim.tbl_filter(function(word)
    return not text:find("%f[%w]" .. vim.pesc(word) .. "%f[^%w-]")
  end, words)
end

local function check_all_windows(columns, lines)
  local project = helpers.sample_repo()
  local editor = fzf_window.open(project, vim.fn.tempname(), ([[
    vim.o.columns, vim.o.lines = %d, %d
    vim.fn.histadd(":", "echo 1")
    vim.cmd.edit("src/query.sql")
    vim.cmd("normal! ma")
  ]]):format(columns, lines))
  for _, window in ipairs(windows_of(project)) do
    editor:run(window.open)
    editor:wait_for_text(window.shown)
    local help = read_help(editor)
    local problem = window.shown .. " in\n" .. help
    assert(not help:find("0x%x%x"), "an address of " .. problem)
    helpers.equal({}, missing_in(help, vim.list_extend(vim.deepcopy(own_keys), window.names)))
    fzf_window.close(editor)
  end
  fzf_window.quit(editor)
end

for _, size in ipairs({ { 60, 15 }, { 80, 24 }, { 170, 46 } }) do
  tests[("the help of every search window names all keys in %d columns and %d lines"):format(unpack(size))] = function()
    check_all_windows(unpack(size))
  end
end

tests["the help stays readable when the editor is resized"] = function()
  local editor = fzf_window.open(helpers.sample_repo(), vim.fn.tempname(), "vim.o.columns, vim.o.lines = 60, 15")
  editor:run("require('fzf-lua').command_history()")
  editor:wait_for_text("Command history")
  editor:type("<F1>")
  assert(not editor:screen():find("shift-up", 1, true), "the small window already shows all keys")
  editor:run("vim.o.columns, vim.o.lines = 120, 40")
  helpers.equal({}, missing_in(editor:screen(), own_keys))
  fzf_window.close(editor)
  fzf_window.quit(editor)
end

return tests
