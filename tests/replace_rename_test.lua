local api = vim.api
local editor = require("editor")
local helpers = require("helpers")
local rename = require("replace.rename")
local require_parser = require("occurrence_samples").require_parser
local with_values = require("replacing").with_values

local tests = {}

local function open(language, text)
  require_parser(language)
  local before = text:match("^[^|]*")
  local lines = vim.split((text:gsub("|", "", 1)), "\n")
  api.nvim_set_current_buf(api.nvim_create_buf(true, false))
  api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.o.eventignore = "all"
  vim.bo.filetype = language
  vim.o.eventignore = ""
  api.nvim_win_set_cursor(0, { select(2, before:gsub("\n", "")) + 1, #before:match("[^\n]*$") })
end

local function start(answers)
  local asked = { replaced = 0 }
  with_values(require("popup"), {
    prompt = function(opts)
      asked.prompt = opts
      opts.submit(answers.name)
    end,
    dialog = function(opts)
      asked.question = opts.title
      local button = vim.iter(opts.buttons):find(function(button)
        return button.label == answers.choice
      end)
      if button and button.action then
        button.action()
      end
    end,
  }, function()
    asked.messages = editor.with_messages(function()
      rename.start(function()
        asked.replaced = asked.replaced + 1
      end)
    end)
  end)
  return asked
end

local function renamed(language, text, name)
  open(language, text)
  start({ name = name or "fresh" })
  local after = table.concat(api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  editor.close_everything()
  return after
end

tests["every place of a local name is changed in one undo step and the cursor stays"] = function()
  open("lua", "local function sum(items)\n  local total = 0\n  return tot|al + items.total\nend\nprint(total)")
  local asked = start({ name = "żółw_2" })
  helpers.equal({ "Rename total", "total" }, { asked.prompt.title, asked.prompt.default })
  helpers.equal({ "Renamed total to żółw_2 in 2 places" }, asked.messages)
  helpers.equal({
    "local function sum(items)", "  local żółw_2 = 0", "  return żółw_2 + items.total", "end", "print(total)",
  }, api.nvim_buf_get_lines(0, 0, -1, false))
  helpers.equal(3, api.nvim_win_get_cursor(0)[1])
  vim.cmd("silent undo")
  helpers.equal("  local total = 0", api.nvim_buf_get_lines(0, 1, 2, false)[1])
  editor.close_everything()
end

tests["names that also name a property or an argument keep the outer name"] = function()
  helpers.equal("function f({ a: fresh = 1 }) { return { a: fresh, b: fresh } }",
    renamed("javascript", "function f({ |a = 1 }) { return { a, b: a } }"))
  helpers.equal("fn f(p: P) -> P { let P { x: fresh } = p; P { x: fresh } }",
    renamed("rust", "fn f(p: P) -> P { let P { |x } = p; P { x } }"))
  helpers.equal("func f(at fresh: Int) -> Int { return fresh }", renamed("swift", "func f(|at: Int) -> Int { return at }"))
  helpers.equal("func f(at fresh: Int) -> Int { return fresh }", renamed("swift", "func f(at |x: Int) -> Int { return x }"))
  helpers.equal("func f(a: Int?) { if let fresh = a { use(fresh) } }", renamed("swift", "func f(a: Int?) { if let |a { use(a) } }"))
end

tests["calls that pass a Python argument by name are mentioned"] = function()
  open("python", "def f(|width):\n    return width\n\nf(width=2)")
  helpers.equal({ "Renamed width to w in 2 places. Not changed: calls with width=" }, start({ name = "w" }).messages)
  editor.close_everything()
end

tests["a name that other files may use is not guessed, the project replace is offered"] = function()
  for _, case in ipairs({
    { "lua", "function |shared() end", "shared is not defined in this file" },
    { "lua", "local a = M.|field", "field is a field or a method" },
    { "javascript", "export const |a = 1", "a is visible outside this file" },
    { "javascript", "const |a = 1; export { a }", "a is visible outside this file" },
    { "javascript", "import { |a } from 'x'", "a comes from another file" },
    { "python", "|total = 1", "total is visible outside this file" },
    { "python", "def f():\n    from a import b\n    return |b", "b comes from another file" },
    { "rust", "mod a { pub fn |run() {} }", "run is visible outside this file" },
  }) do
    local language, text, reason = unpack(case)
    open(language, text)
    local before = api.nvim_buf_get_lines(0, 0, -1, false)
    local asked = start({ name = "fresh", choice = "Replace in Files" })
    helpers.equal(reason, asked.question)
    helpers.equal({ 1, before }, { asked.replaced, api.nvim_buf_get_lines(0, 0, -1, false) })
    helpers.equal(0, start({ name = "fresh", choice = "Cancel" }).replaced)
    editor.close_everything()
  end
end

tests["private names of a module are local to the file"] = function()
  helpers.equal("const fresh = 1; module.exports = { a: fresh }", renamed("javascript", "const |a = 1; module.exports = { a }"))
  helpers.equal("import { a as fresh } from 'x'; fresh()", renamed("javascript", "import { a as |b } from 'x'; b()"))
  helpers.equal("export function f(fresh) { return fresh }", renamed("javascript", "export function f(|a) { return a }"))
  helpers.equal("local fresh = 1\nreturn { a = fresh }", renamed("lua", "local |a = 1\nreturn { a = a }"))
end

tests["a name that is already used in the scope or belongs to the language needs a confirmation"] = function()
  local text = "local |a = 1\nlocal b = 2\nprint(a, b)"
  open("lua", text)
  local asked = start({ name = "b", choice = "Cancel" })
  helpers.equal("b is already used in this scope", asked.question)
  helpers.equal("print(a, b)", api.nvim_buf_get_lines(0, 2, 3, false)[1])
  start({ name = "b", choice = "Rename" })
  helpers.equal("print(b, b)", api.nvim_buf_get_lines(0, 2, 3, false)[1])
  editor.close_everything()
  open("lua", "local function f() local |a = 1 end\nlocal b = 2")
  helpers.equal(nil, start({ name = "b" }).question)
  helpers.equal("end is a word of the language", start({ name = "end" }).question)
  editor.close_everything()
end

tests["a word that cannot be a name changes nothing"] = function()
  for _, name in ipairs({ "two words", "1a", "", "end", "a.b" }) do
    helpers.equal("local a = 1", renamed("lua", "local |a = 1", name))
  end
end

tests["the cursor has to stand on a name of a buffer that can be changed"] = function()
  open("lua", "local a |= 1")
  helpers.equal({ "No name under the cursor" }, start({}).messages)
  api.nvim_win_set_cursor(0, { 1, 6 })
  vim.bo.modifiable = false
  helpers.equal({ "Buffer is not modifiable" }, start({}).messages)
  editor.close_everything()
end

return tests
