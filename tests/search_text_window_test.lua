local fzf_window = require("fzf_window")
local helpers = require("helpers")

local tests = {}

local function open_search()
  local folder = vim.fn.tempname()
  local project, state = folder .. "/project", folder .. "/state"
  helpers.write(project .. "/src/one.lua", { "local token = 1", "return token" })
  helpers.write(project .. "/src/two.lua", { "return value(token)" })
  helpers.write(state .. "/nvim/grep_history", { "older", "token" })
  local editor = fzf_window.open(project, state, [[
    paste_before, listeners_before = vim.paste, vim.on_key()
    require("ui.search.text").live_grep()
  ]])
  return editor, state .. "/nvim/grep_history"
end

local function listens(editor)
  return editor:run("return vim.paste ~= paste_before or vim.on_key() ~= listeners_before")
end

tests["the real window searches, typing replaces the last query and closing cleans up"] = function()
  local editor, history = open_search()
  fzf_window.wait_for(editor, { "> token", "3 matches in 2 files", "one.lua", "two.lua" })
  helpers.equal(true, listens(editor))
  editor:type("value")
  fzf_window.wait_for(editor, { "> value", "1 match in 1 file", "return value(token)" })
  helpers.equal(false, listens(editor))
  fzf_window.close(editor)
  helpers.equal(false, listens(editor))
  helpers.equal({ "older", "token", "value" }, vim.fn.readfile(history))
  fzf_window.quit(editor)
end

tests["closing the window without typing gives paste and keys back"] = function()
  local editor, history = open_search()
  fzf_window.wait_for(editor, { "> token", "3 matches in 2 files" })
  helpers.equal(true, listens(editor))
  fzf_window.close(editor)
  helpers.equal(false, listens(editor))
  helpers.equal({ "older", "token" }, vim.fn.readfile(history))
  fzf_window.quit(editor)
end

return tests
