local editor = require("editor")
local helpers = require("helpers")
local typing = require("typing")
local api = vim.api
local tests = {}

require("editing.surround").setup()

tests["a selection is wrapped"] = function()
  typing.check("text", {
    { "a |żół b", "vegs(", "a (żół) b" },
    { "a |bc d", "vegs]", "a [bc] d" },
    { "a |bc d", "vegs*", "a *bc* d" },
    { "a |bc d", 'vegstb class="x"<CR>', 'a <b class="x">bc</b> d' },
    { "  |bc\nd ", "Vjgs{", "  {bc\nd} " },
    { "|abc\nabc", "l<C-v>jgs`", "a`b`c\na`b`c" },
    { "a|bż c\nabż c", "<C-v>jlgs`", "a`bż` c\na`bż` c" },
    { "a |bc d", "vegsxd", "a  d" },
    { "a |bc de", "vegs(W.", "a (bc) (de)" },
  })
end

tests["a motion is wrapped and repeated"] = function()
  typing.check("text", {
    { "|one two three", "gsaw)W.", "(one) (two) three" },
    { "|one two", 'gsaiw"W.', '"one" "two"' },
    { "one| two", "gsa$)", "one( two)" },
    { "|one\n\ntwo\n", "gsaG[", "[one\n\ntwo]\n" },
    { "|one two", "gsaiwta<CR>W.", "<a>one</a> <a>two</a>" },
    { "|one", "gsa<Esc>x", "ne" },
    { "|one", "gsaiw<Esc>x.", "e" },
  })
end

tests["the surrounding pair is removed or changed"] = function()
  typing.check("text", {
    { "f(a, g(b)|, c)", "gsd(", "fa, g(b), c" },
    { "f(a, g(|b), c)", "gsd).", "fa, gb, c" },
    { "f(|\n  a\n)", "gsc({", "f{\n  a\n}" },
    { "[a {b |c} d]", "gsdb.", "a b c d" },
    { "say \"it's |so\"", "gsdq", "say it's so" },
    { "a \"b\" |c \"d\"", 'gscq\'', "a \"b\" c \"d\"" },
    { "**b|old**", "gsd*", "*bold*" },
    { "*a **b|** c*", "gsc*_", "*a *_b_* c*" },
    { "_a_b |c_", "gsd_", "a_b c" },
    { "\"one |two\nthree\" x", 'gsd"', "one two\nthree x" },
    { "<div a='1'>\n<b>x|</b></div>", "gsdt.", "\nx" },
    { "<b>x|</b>", "gsct(", "(x)" },
    { "(x|)", "gsc(ti<CR>", "<i>x</i>" },
  })
end

tests["quotes inside a string are nearer than the string itself"] = function()
  typing.open({ "x = 'a ' .. [[b \"c\" d]]" }, { 1, 16 }, "lua")
  typing.press("gsdq")
  helpers.equal({ "x = 'a ' .. [[b c d]]" }, typing.lines())
end

tests["brackets in strings do not count"] = function()
  typing.check("lua", {
    { 'f(")", |a)', "gsd(", 'f")", a' },
    { 'f("(a|)", b)', "gsd(", 'f("a", b)' },
    { 'f("a|)", b)', "gsd(", 'f"a)", b' },
    { "x = [[a |b]]", "gsdb", "x = [a b]" },
    { "x = 'don\\'t |a'", "gscq\"", 'x = "don\\\'t a"' },
  })
end

tests["the cursor stays on its character"] = function()
  typing.open({ "f(a, <b>)" }, { 1, 3 })
  typing.press("gsd(")
  helpers.equal({ 1, 2 }, api.nvim_win_get_cursor(0))
  typing.open({ "f(abc)" }, { 1, 5 })
  typing.press("gsc(tdiv<CR>")
  helpers.equal({ "f<div>abc</div>" }, typing.lines())
  helpers.equal({ 1, 9 }, api.nvim_win_get_cursor(0))
end

tests["surrounding is one undo step"] = function()
  typing.open({ "one two" })
  typing.press("gsa$(")
  helpers.equal({ "(one two)" }, typing.lines())
  typing.press("gsc([")
  helpers.equal({ "[one two]" }, typing.lines())
  typing.press("u")
  typing.press("u")
  helpers.equal({ "one two" }, typing.lines())
end

tests["a cancelled motion leaves the last change to the dot"] = function()
  typing.open({ "one two" })
  local before = vim.go.operatorfunc
  typing.press("gsa<Esc>")
  assert(vim.wait(1000, function()
    return vim.go.operatorfunc == before
  end, 5), vim.go.operatorfunc)
end

tests["what cannot be surrounded only warns"] = function()
  local warnings = editor.with_messages(function()
    typing.open({ "one" })
    typing.press("gsd(")
    typing.press("gsdx")
    typing.press("gsaiwx")
    typing.press("gsc([")
    vim.bo.modifiable = false
    typing.press("gsaiw(")
    typing.press("vgs(")
  end)
  helpers.equal({ "one" }, typing.lines())
  helpers.equal({
    "No surrounding (", "Unknown surrounding x", "Cannot surround with x", "No surrounding (",
    "Buffer is not modifiable", "Buffer is not modifiable",
  }, warnings)
end

tests["every surround key is described"] = function()
  for key, mode in pairs({ gs = "x", gsa = "n", gsd = "n", gsc = "n" }) do
    assert(vim.fn.maparg(key, mode, false, true).desc:find("^%u%l+ %u%l+$"), key)
  end
end

return tests
