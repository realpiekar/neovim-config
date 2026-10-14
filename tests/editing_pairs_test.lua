local helpers = require("helpers")
local typing = require("typing")
local fn = vim.fn
local tests = {}

require("editing.pairs").setup()

tests["brackets close where it makes sense"] = function()
  typing.check("text", {
    { "|", "ifoo(bar<Esc>", "foo(bar)" },
    { "|", "ifoo(bar)x<Esc>", "foo(bar)x" },
    { "|word", "i(<Esc>", "(word" },
    { "f(|)", "i[x]<Esc>", "f([x])" },
    { "|, b", "i{<Esc>", "{}, b" },
    { "bar|)", "i(<Esc>", "bar()" },
    { "f(g(x|)", "i)<Esc>", "f(g(x))" },
    { "\\|", "i(<Esc>", "\\(" },
    { "|", 'i"a(b)" x<Esc>', '"a(b)" x' },
    { "(|)", "i<BS><Esc>", "" },
    { "(|)", "ia<BS><BS>x<Esc>", "x" },
    { "(|a)", "i<BS><Esc>", "a)" },
  })
end

tests["quotes pair outside words and strings"] = function()
  typing.check("text", {
    { "|", "isay \"it\"!<Esc>", 'say "it"!' },
    { "|", "idon't l'été 'x'<Esc>", "don't l'été 'x'" },
    { "|", 'i"""a"""<Esc>', '"""a"""' },
    { "|", "i```lua<CR>x<CR>```<Esc>", "```lua\nx\n```" },
    { "\"|\"", "i<BS><Esc>", "" },
    { "\"a\"|\"b\"", "i<BS><Esc>", '"a"b"' },
    { "|", 'i"a\\"b"<Esc>', '"a\\"b"' },
  })
end

tests["quotes know the filetype"] = function()
  typing.check("python", {
    { "|", 'if"a" + rb\'b<Esc>', 'f"a" + rb\'b\'' },
    { "|", 'iif"<Esc>', 'if"' },
  })
  typing.check("rust", {
    { "|", "ifn f<'a>(x: &'a str, y: 'b<Esc>", "fn f<'a>(x: &'a str, y: 'b)" },
    { "x = |", "a'c<Esc>", "x = 'c'" },
  })
  typing.check("lua", {
    { "-- a |", "a'<Esc>", "-- a '" },
    { 'x = "a |"', "i'<Esc>", 'x = "a \'"' },
    { "x = |", "a'<Esc>", "x = ''" },
  })
end

tests["Enter between brackets opens an indented line"] = function()
  typing.check("lua", { { "if a then\n  f({|})\nend", "i<CR>x<Esc>", "if a then\n  f({\n    x\n  })\nend" } })
  typing.check("scala", { { "a.map {|}", "i x =><CR>x<Esc>", "a.map { x =>\n  x\n}" } })
  typing.check("text", { { "  f(|)", "i<CR>x<Esc>", "  f(\n      x\n  )" }, { "a|b", "i<CR><Esc>", "a\nb" } })
  typing.check("lua", { { "|if a then\n  b()\nend", "O{<CR>x<Esc>", "{\n  x\n}\nif a then\n  b()\nend" } })
  typing.check("javascript", { { "a = {|}\n\tb", "i<CR>x<Esc>", "a = {\n\tx\n}\n\tb" } })
  typing.open({ "" }, nil, "lua")
  typing.press("ix = {<CR>a<Esc>")
  helpers.equal({ "x = {", "    a", "}" }, typing.lines())
  typing.press("u")
  helpers.equal({ "" }, typing.lines())
end

tests["typed pairs are repeated and undone together"] = function()
  typing.open({ "", "" })
  typing.press('if("a", [b])<Esc>')
  typing.press("j.")
  helpers.equal({ 'f("a", [b])', 'f("a", [b])' }, typing.lines())
  typing.press("u")
  helpers.equal({ 'f("a", [b])', "" }, typing.lines())
end

local function expect_repeated(filetype, lines, keys, expected, cursor)
  typing.open(lines, nil, filetype)
  typing.press(keys)
  local got = table.concat(typing.lines(), "\n")
  assert(got == expected, ("%s\nexpected %q\ngot      %q"):format(keys, expected, got))
  if cursor then
    helpers.equal(cursor, vim.api.nvim_win_get_cursor(0))
  end
end

tests["a dot repeats a closed bracket with Enter inside"] = function()
  local one, two = { "one" }, { "one", "  two" }
  expect_repeated("text", two, "o{<CR>x<Esc>G.", "one\n{\n  x\n}\n  two\n  {\n    x\n  }", { 7, 4 })
  expect_repeated("text", one, "o{<CR>x<Esc>.", "one\n{\n    x\n    {\n        x\n    }\n}", { 5, 8 })
  expect_repeated("lua", two, "Af({<CR>g(1, 'a')<Esc>G.",
    "onef({\n  g(1, 'a')\n})\n  twof({\n    g(1, 'a')\n  })")
  expect_repeated("javascript", { "a b", "", "a b" }, "cwif (x) {<CR>y(1);<CR>z<Esc>G0.",
    "if (x) {\n    y(1);\n    z\n} b\n\nif (x) {\n    y(1);\n    z\n} b")
  expect_repeated("lua", { "a = {}", "  b = {}" }, "f}i<CR>x<Esc>G$.", "a = {\n  x\n}\n  b = {\n    x\n  }")
end

tests["a count repeats whole brackets closed automatically"] = function()
  expect_repeated("text", { "one" }, "of(a<Esc>2.", "one\nf(a)\nf(a)\nf(a)", { 4, 2 })
  expect_repeated("text", { "one" }, "2of(a<Esc>.", "one\nf(a)\nf(a)\nf(a)\nf(a)")
  expect_repeated("text", { "" }, '3if("ż<Esc>', 'f("ż")f("ż")f("ż")', { 1, 17 })
  expect_repeated("text", { "one", "two" }, "o{<CR>x<Esc>G2.",
    "one\n{\n    x\n}\ntwo\n{\n    x\n}\n{\n    x\n}", { 10, 4 })
  expect_repeated("text", { "one", "two" }, "2A{<CR>x<Esc>", "one{\n    x\n}{\n    x\n}\ntwo")
  expect_repeated("text", { "one two six", "ten" }, "2cw(<Esc>G0.", "() six\n()")
end

tests["a repeated bracket is undone at once"] = function()
  local once = "one\n{\n    x\n}\ntwo"
  expect_repeated("text", { "one", "two" }, "o{<CR>x<Esc>G.u", once)
  expect_repeated("text", { "one", "two" }, "o{<CR>x<Esc>G3.u", once)
  expect_repeated("text", { "one", "two" }, "3o{<CR>x<Esc>u", "one\ntwo")
end

tests["a dot keeps the indentation Neovim gives outside brackets"] = function()
  local lines = { "foo()", "  bar baz qux" }
  expect_repeated("text", lines, "f)i<CR>x<Esc>Gfz.", "foo(\n  x\n)\n  bar ba\n  xz qux", { 5, 2 })
  expect_repeated("text", lines, "f)i<CR>x<Esc>Gfzi<C-j>x<Esc>", "foo(\n  x\n)\n  bar ba\n  xz qux")
  expect_repeated("text", { "foo()" }, "f)i<CR>x<Esc>..", "foo(\n    \n    \n    xxx\n)", { 4, 4 })
  expect_repeated("python", { "    call()", "    q = f(one, two)" }, "f)i<CR><Esc>G$Fo.",
    "    call(\n\n    )\n    q = f(one, tw\n          o)")
end

tests["a dot opens a block only after Enter, not after Ctrl+J"] = function()
  expect_repeated("text", { "a()", "b()" }, "f)i<CR>x<Esc>uf)i<C-j>x<Esc>G$.", "a(\nx)\nb(\nx)")
end

tests["a dot indents a block like typing in that place"] = function()
  expect_repeated("text", { "one", "  two" }, "o{<CR>x<CR><CR>y<Esc>G.",
    "one\n{\n  x\n\n  y\n}\n  two\n  {\n    x\n\n    y\n  }")
  typing.open({ "" })
  typing.press("i{<CR>x<CR>y<Esc>")
  helpers.equal({ "{", "    x", "    y", "}" }, typing.lines())
  typing.open({ "a", "\tb" })
  vim.bo.expandtab = false
  typing.press(".")
  helpers.equal({ "{", "\tx", "\ty", "}a", "\tb" }, typing.lines())
end

tests["a repeated bracket leaves the marks on the last character"] = function()
  local two = { "one", "two" }
  expect_repeated("text", two, "2o{<CR>x<Esc>ggginew<Esc>", "one\n{\n    x\n}\n{\n    xnew\n}\ntwo")
  expect_repeated("text", two, "o{<CR>x<Esc>G.ggginew<Esc>", "one\n{\n    x\n}\ntwo\n{\n    xnew\n}")
  expect_repeated("text", { "one" }, "2A(a<Esc>ginew<Esc>", "one(a)(anew)")
  expect_repeated("text", two, "o{<CR>x<Esc>G.gg`.", "one\n{\n    x\n}\ntwo\n{\n    x\n}", { 7, 4 })
  expect_repeated("text", two, "o{<CR>x<Esc>G.ggg;", "one\n{\n    x\n}\ntwo\n{\n    x\n}", { 7, 4 })
  expect_repeated("text", two, "o{<CR>x<Esc>G.`[v`]rZ", "one\n{\n    x\n}\ntwo\nZ\nZZZZZ\n}")
end

tests["a count leaves no spaces in the empty blocks it repeats"] = function()
  expect_repeated("text", { "one" }, "2o{<CR><Esc>", "one\n{\n\n}\n{\n\n}")
  expect_repeated("text", { "f()" }, "f)2i<CR>x<Esc>", "f(\n    x\n    x\n)", { 3, 4 })
end

tests["a dot repeats a bracket around a literal Escape"] = function()
  expect_repeated("text", { "a", "b" }, "2A(<C-v><Esc>x<Esc>j.", "a(\27x)(\27x)\nb(\27x)(\27x)")
end

tests["a macro repeats a block with a dot"] = function()
  fn.setreg("q", "G.")
  expect_repeated("text", { "one", "two" }, "o{<CR>x<Esc>@q", "one\n{\n    x\n}\ntwo\n{\n    x\n}")
  fn.setreg("q", "i\rx\27")
  expect_repeated("text", { "a()", "b()" }, "f)@qG$.", "a(\nx)\nb(\nx)")
end

tests["a dot repeats only what was typed after moving away from a bracket"] = function()
  expect_repeated("text", { "", "" }, "i(a<Left><Left>b<Esc>G.", "b(a)\nb")
  expect_repeated("text", { "", "" }, "i{<CR>x<Down><End>b<Esc>G.", "{\n    x\n}b\nb")
  expect_repeated("text", { "", "" }, "i(a<Esc>ob<Esc>G.", "(a)\nb\n\nb")
end

tests["pairs are off in prompts, scratch buffers, commit messages, big files and macros"] = function()
  for _, options in ipairs({ { buftype = "nofile" }, { filetype = "gitcommit" }, { filetype = "bigfile" } }) do
    typing.open({ "" })
    local option, value = next(options)
    vim.bo[option] = value
    typing.press("i(\"{<CR><Esc>")
    helpers.equal({ '("{', "" }, typing.lines())
    vim.bo.buftype = ""
  end
  typing.open({ "" })
  fn.setreg("q", "i(\27")
  typing.press("@q")
  helpers.equal({ "(" }, typing.lines())
  typing.open({ "" })
  typing.press("Ra(<Esc>")
  helpers.equal({ "a(" }, typing.lines())
end

return tests
