local editor = require("editor")
local helpers = require("helpers")
local typing = require("typing")
local api, fn = vim.api, vim.fn
local tests = {}

require("editing.move").setup()

tests["a line moves with its cursor and stops at the edges"] = function()
  typing.open({ "one", "two", "three" }, { 1, 2 })
  typing.press("<M-S-Down>")
  helpers.equal({ "two", "one", "three" }, typing.lines())
  helpers.equal({ 2, 2 }, api.nvim_win_get_cursor(0))
  typing.press("5<M-S-Down>")
  helpers.equal({ "two", "three", "one" }, typing.lines())
  local change = fn.changenr()
  typing.press("<M-S-Down>")
  helpers.equal(change, fn.changenr())
  typing.press("2<M-S-Up>")
  helpers.equal({ "one", "two", "three" }, typing.lines())
  helpers.equal({ 1, 2 }, api.nvim_win_get_cursor(0))
end

tests["moves in a row are one undo step and other changes are not"] = function()
  typing.open({ "one", "two", "three", "four" })
  typing.press("x")
  typing.press("<M-S-Down>")
  typing.press("<M-S-Down>")
  typing.press("<M-S-Down>")
  helpers.equal({ "two", "three", "four", "ne" }, typing.lines())
  typing.press("u")
  helpers.equal({ "ne", "two", "three", "four" }, typing.lines())
  typing.press("u")
  helpers.equal({ "one", "two", "three", "four" }, typing.lines())
end

tests["selected lines move and stay selected"] = function()
  typing.open({ "a", "bcd", "efg", "h", "i" }, { 2, 1 })
  typing.press("Vj<M-S-Down><M-S-Down><Esc>")
  helpers.equal({ "a", "h", "i", "bcd", "efg" }, typing.lines())
  typing.press("ggVj2<M-S-Down>d")
  helpers.equal({ "i", "bcd", "efg" }, typing.lines())
end

tests["the selection keeps its ends after a move"] = function()
  typing.open({ "a", "bcd", "efg", "h" }, { 2, 1 })
  typing.press("vjo<M-S-Down><Esc>")
  helpers.equal({ { 3, 1 }, { 4, 1 }, { 3, 1 } }, {
    api.nvim_buf_get_mark(0, "<"), api.nvim_buf_get_mark(0, ">"), api.nvim_win_get_cursor(0),
  })
  helpers.equal({ "a", "h", "bcd", "efg" }, typing.lines())
end

tests["a moved line takes the indent of its new place"] = function()
  typing.open({ "local a = 1", "if a then", "  print(a)", "end", "return a" }, { 1, 6 }, "lua")
  typing.press("<M-S-Down>")
  helpers.equal({ "if a then", "  local a = 1", "  print(a)", "end", "return a" }, typing.lines())
  helpers.equal({ 2, 8 }, api.nvim_win_get_cursor(0))
  typing.press("2<M-S-Down>")
  helpers.equal({ "if a then", "  print(a)", "end", "local a = 1", "return a" }, typing.lines())
  helpers.equal({ 4, 6 }, api.nvim_win_get_cursor(0))
  typing.press("u")
  helpers.equal({ "local a = 1", "if a then", "  print(a)", "end", "return a" }, typing.lines())
end

tests["a moved block keeps its shape"] = function()
  typing.open({ "function f() {", "\tif a {", "\t\tb();", "\t}", "}", "", "last();" }, { 2, 0 }, "javascript")
  typing.press("V2j3<M-S-Down><Esc>")
  helpers.equal({ "function f() {", "}", "", "last();", "if a {", "\tb();", "}" }, typing.lines())
end

tests["the indent stays where the rule does not match the file"] = function()
  typing.open({ "x = 1", "if x:", "    y()", "z()" }, { 1, 0 }, "python")
  typing.press("<M-S-Down>")
  helpers.equal({ "if x:", "x = 1", "    y()", "z()" }, typing.lines())
  typing.open({ "one", "  two", "three" }, { 1, 0 }, "text")
  typing.press("<M-S-Down>")
  helpers.equal({ "  two", "one", "three" }, typing.lines())
end

tests["a line moves while typing and the text goes on"] = function()
  typing.open({ "one", "two", "three" })
  typing.press("A 1<M-S-Down>2<M-S-Down>3<Esc>")
  helpers.equal({ "two", "three", "one 123" }, typing.lines())
end

tests["moving while typing is its own undo step"] = function()
  typing.open({ "one", "two", "three" })
  typing.press("A more<M-S-Down><M-S-Down> text<Esc>")
  helpers.equal({ "two", "three", "one more text" }, typing.lines())
  typing.press("u")
  helpers.equal({ "two", "three", "one more" }, typing.lines())
  typing.press("u")
  helpers.equal({ "one more", "two", "three" }, typing.lines())
  typing.press("u")
  helpers.equal({ "one", "two", "three" }, typing.lines())
end

tests["closed folds move as a whole and are jumped over"] = function()
  typing.open({ "a", "b1", "b2", "b3", "c" })
  vim.wo.foldmethod = "manual"
  vim.cmd("2,4fold")
  typing.press("<M-S-Down>")
  helpers.equal({ "b1", "b2", "b3", "a", "c" }, typing.lines())
  helpers.equal({ 1, 3 }, { fn.foldclosed(1), fn.foldclosedend(1) })
  typing.press("gg<M-S-Down>")
  helpers.equal({ "a", "b1", "b2", "b3", "c" }, typing.lines())
  helpers.equal({ 2, 4, 2 }, { fn.foldclosed(3), fn.foldclosedend(3), fn.line(".") })
  typing.press("<M-S-Down>")
  helpers.equal({ "a", "c", "b1", "b2", "b3" }, typing.lines())
  vim.cmd("normal! zE")
  typing.press("<M-S-Up>")
  helpers.equal({ "a", "b1", "b2", "b3", "c" }, typing.lines())
end

tests["a locked buffer only warns"] = function()
  local warnings = editor.with_messages(function()
    typing.open({ "one", "two" })
    vim.bo.modifiable = false
    typing.press("<M-S-Down>")
  end)
  helpers.equal({ "Buffer is not modifiable" }, warnings)
  helpers.equal({ "one", "two" }, typing.lines())
end

return tests
