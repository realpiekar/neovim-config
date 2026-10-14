local editor = require("editor")
local helpers = require("helpers")
local typing = require("typing")
local api, fn = vim.api, vim.fn
local tests = {}

require("editing.duplicate").setup()

tests["a line is duplicated below and the registers stay"] = function()
  typing.open({ "one", "two" }, { 1, 2 })
  fn.setreg('"', "kept")
  typing.press(" cd")
  helpers.equal({ "one", "one", "two" }, typing.lines())
  helpers.equal({ 2, 2 }, api.nvim_win_get_cursor(0))
  typing.press("2 cd")
  helpers.equal({ "one", "one", "one", "one", "two" }, typing.lines())
  helpers.equal({ 4, 2 }, api.nvim_win_get_cursor(0))
  typing.press("u")
  helpers.equal({ "one", "one", "two" }, typing.lines())
  helpers.equal("kept", fn.getreg('"'))
end

tests["duplicated lines stay selected"] = function()
  typing.open({ "one", "two", "three" })
  typing.press("Vj cd<Esc>")
  helpers.equal({ "one", "two", "one", "two", "three" }, typing.lines())
  helpers.equal({ 3, 4 }, { fn.line("'<"), fn.line("'>") })
end

tests["selected text is duplicated behind the selection"] = function()
  typing.open({ "ża, żb" })
  typing.press("vl cdrx")
  helpers.equal({ "żaxx, żb" }, typing.lines())
  typing.open({ "aż b" }, { 1, 1 })
  typing.press("v cdrx")
  helpers.equal({ "ażx b" }, typing.lines())
  typing.open({ "one two", "three" }, { 1, 4 })
  typing.press("vj0 cd<Esc>")
  helpers.equal({ "one two", "ttwo", "three" }, typing.lines())
  helpers.equal({ { 2, 1 }, { 3, 0 } }, { api.nvim_buf_get_mark(0, "<"), api.nvim_buf_get_mark(0, ">") })
  typing.open({ "abc", "next" }, { 1, 1 })
  typing.press("v$2 cd<Esc>")
  helpers.equal({ "abc", "bc", "bc", "next" }, typing.lines())
  typing.open({ "abc" }, { 1, 1 })
  typing.press("v$ cdd")
  helpers.equal({ "abc", "" }, typing.lines())
end

tests["a block and a locked buffer only warn"] = function()
  local warnings = editor.with_messages(function()
    typing.open({ "one" })
    typing.press("<C-v> cd<Esc>")
    vim.bo.modifiable = false
    typing.press(" cd")
  end)
  helpers.equal({ "A block selection cannot be duplicated", "Buffer is not modifiable" }, warnings)
  helpers.equal({ "one" }, typing.lines())
end

return tests
