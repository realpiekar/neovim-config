local fzf_window = require("fzf_window")
local helpers = require("helpers")
local equal = helpers.equal
local tests = {}

local function open(name, entries)
  local project = vim.uv.fs_realpath(vim.fn.tempname():match("^(.*)/"))
  local editor = fzf_window.open(project, vim.fn.tempname(), "")
  editor:run([[
    local name, entries = ...
    for _, entry in ipairs(entries) do
      vim.fn.histadd(name == "command_history" and ":" or "/", entry)
    end
    require("fzf-lua")[name]()
  ]], name, entries)
  return editor
end

local function rows(editor)
  return vim.iter(vim.split(editor:screen(), "\n")):map(function(line)
    return line:match("^│▌ ?(.-)%s*│")
  end):totable()
end

local function wait_for_rows(editor, expected)
  local shown
  vim.wait(5000, function()
    shown = rows(editor)
    return vim.deep_equal(expected, shown)
  end, 50)
  equal(expected, shown)
end

local function finish(editor)
  fzf_window.close(editor)
  fzf_window.quit(editor)
end

for _, name in ipairs({ "command_history", "search_history" }) do
  tests[name .. " has no empty row for a repeated or blank entry"] = function()
    local editor = open(name, { "one", "two", "one", " ", "three", "one", "two" })
    wait_for_rows(editor, { "two", "one", "three" })
    finish(editor)
  end
end

tests["an entry of several lines takes one row"] = function()
  local editor = open("command_history", { "one", "let text = 'a\n\nb'" })
  wait_for_rows(editor, { "let text = 'a␊␊b'", "one" })
  finish(editor)
end

for name, sample in pairs({
  ["a command with a line break runs from the history as it was typed"] = {
    keys = ":s/,/;<C-v><C-j>;/<CR>", list = "command_history", row = "s/,/;␊;/", choose = "<CR>",
    lines = { "a;\0;b", "c;\0;d" }, search = ",", message = "",
  },
  ["a command with a line break can be edited before it runs again"] = {
    keys = ":s/,/;<C-v><C-j>;/<CR>", list = "command_history", row = "s/,/;␊;/", choose = "<C-e>", then_type = "e<CR>",
    lines = { "a;\0;b", "c;\0;d" }, search = ",", message = "",
  },
  ["a search with a line break is repeated as it was typed"] = {
    keys = "/b<C-v><C-j>c<CR>", list = "search_history", row = "b␊c", choose = "<CR>",
    lines = { "a,b", "c,d" }, search = "b\nc", message = "E486: Pattern not found: b\nc",
  },
}) do
  tests[name] = function()
    local editor = open("command_history", {})
    fzf_window.close(editor)
    editor:run("vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'a,b', 'c,d' })")
    editor:type(sample.keys)
    editor:run("vim.cmd('messages clear') vim.cmd('2') vim.fn.setreg('/', '') require('fzf-lua')[...]()", sample.list)
    wait_for_rows(editor, { sample.row })
    editor:type(sample.choose)
    editor:wait_for("closed list", function()
      return editor:run("return #vim.api.nvim_list_wins()") == 1
    end)
    editor:type(sample.then_type or "")
    equal({ sample.lines, sample.search, sample.message }, editor:run([[
      return { vim.api.nvim_buf_get_lines(0, 0, -1, false), vim.fn.getreg("/"), vim.trim(vim.fn.execute("messages")) }
    ]]))
    fzf_window.quit(editor)
  end
end

tests["deleting a row removes the entry that the row shows"] = function()
  local editor = open("command_history", { "one", "two", " ", "three", "one" })
  wait_for_rows(editor, { "one", "three", "two" })
  editor:type("two")
  wait_for_rows(editor, { "two" })
  editor:type("<C-x>")
  wait_for_rows(editor, {})
  editor:type("<C-u>")
  wait_for_rows(editor, { "one", "three" })
  equal({ "one", "three", " " }, editor:run("return { vim.fn.histget(':', -1), vim.fn.histget(':', -2), vim.fn.histget(':', -3) }"))
  finish(editor)
end

return tests
