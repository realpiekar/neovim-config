local helpers = require("helpers")
local samples = require("occurrence_samples")
local occurrences = require("occurrences")

local api = vim.api
local check, open_buffer = samples.check, samples.open_buffer
local tests = {}

tests["lua: locals start after their declaration"] = function()
  check("lua", [[
    print(‹total›)
    local total = ‹total›
    print(total)
  ]], [[
    print(total)
    local «total» = total
    print(‹total›)
    local function add(total)
      return total
    end
    «total» = ‹total› + 1
  ]], [[
    local function add(«total»)
      for index, total in ipairs(‹total›) do
        print(total)
      end
      if ‹total› then
        local total = 1
        print(total)
      else
        print(‹total›)
      end
    end
  ]], [[
    repeat
      local «total» = load()
    until ‹total›
    print(total)
  ]], [[
    for «index» = 1, index do
      print(‹index›)
    end
  ]], [[
    local function ‹add›(value)
      return ‹add›(value)
    end
    ‹add›(1)
  ]])
end

tests["lua: fields are members"] = function()
  check("lua", [[
    local M = { «total» = 1, [total] = 2, total }
    function M.‹total›() end
    function M:add(total)
      self.«total» = total
      return M:‹total›()
    end
  ]], [[
    local M = {}
    function M:add()
      return function()
        return ‹self›.total
      end
    end
    function M:other()
      return self
    end
  ]])
end

tests["lua: keywords, literals and comments are not names"] = function()
  check("lua", [[
    ×local ×function show(value×) ×-- value
      ×return value ×.. ×"va×lue" ×, ×nil, ×true, ×12
    ×end
    ×for ×_, value ×in pairs(value) ×do ×end
  ]])
end

tests["shell: variables are global unless declared local"] = function()
  check("bash", [[
    «total»=1
    add() {
      echo "$‹total› ${‹total›:-1} total"
      «total»+=1
    }
    show() {
      local total=$‹total›
      echo "$total"
    }
    (( «total»++ ))
    unset ‹total›
  ]], [[
    total=1
    add() {
      local step=1 «total»=$total
      «total»=2
      echo $((‹total› + step))
    }
    echo $total
  ]], [[
    while read -r «line»; do echo "$‹line›"; done
    for «line» in a b; do echo "$‹line›"; done
  ]])
end

tests["shell: functions and variables have separate names"] = function()
  check("bash", [[
    ‹total›() { echo "$total"; }
    trap ‹total› EXIT
    total=$(‹total› total)
  ]], [[
    ×if [ ×-f x ]×; ×then echo ×"a" ×# a
    ×fi
    ×: ×1
  ]])
end

tests["sql: the same kind of name, whatever the case"] = function()
  check("sql", [[
    SELECT u.‹name›, count(name.id) AS total FROM users u WHERE u.‹NAME› = 'name' ORDER BY ‹name›;
    CREATE TABLE users (id INT, ‹name› TEXT);
  ]], [[
    WITH ‹recent› AS (SELECT id AS recent FROM orders) SELECT ‹recent›.id FROM ‹Recent›;
  ]], [[
    SELECT ‹count›(id), ‹COUNT›(name) FROM count;
  ]], [[
    ×SELECT id ×FROM users ×WHERE id ×= ×1 ×AND name = ×'na×me' ×-- id
  ]])
end

tests["hocon: key segments and substitutions"] = function()
  check("hocon", [[
    db.‹url› = "url"
    db { ‹url› = ${db.‹url›}, other.‹url› = url }
  ]], [[
    ×# url
    url = ×"u×rl"
    done = ×true
    size = ×12
  ]])
end

tests["a language without its own query matches equal names"] = function()
  check("c", [[
    int ‹total›(int count) { return ‹total›(count + 1); } // total
    char *name = "total";
  ]], [[
    int total(void) ×{ ×return ×1; } ×// total
  ]])
end

tests["broken code does not raise an error"] = function()
  local broken = {
    python = "def f(total:\n  total = (\nclass\n  x.\nfor in total\n",
    swift = "struct A { var total: Int { get\nfunc f(total { if let = total, case .\n",
    rust = "fn f(total: { let = total; match total { Some( => \nimpl {\n",
    go = "package a\nfunc f(total { if total := ; for := range {\n",
    typescript = "function f({ total, { const [ = total; class { total = \n",
    tsx = "const a = ({ total }) => <div total={total>{total\n",
    javascript = "function f({ total, { const [ = total; class { total = \n",
    scala = "class A(total: { def f(total = total match { case Some( =>\n",
    lua = "local total = function( for total in\nend end total.\n",
    bash = "total=$( if [ $total; local total=${total\n",
    sql = "SELECT total, FROM WHERE total = ( INSERT total\n",
    hocon = "total { total = ${total, a.\n",
  }
  for language, text in pairs(broken) do
    samples.require_parser(language)
    for length = 1, #text do
      local lines = vim.split(text:sub(1, length), "\n")
      local buf = open_buffer(language, lines)
      for row, line in ipairs(lines) do
        for column = 0, #line do
          assert(occurrences.find(buf, row - 1, column), language)
        end
      end
      api.nvim_buf_delete(buf, { force = true })
    end
  end
end

tests["the places follow the text of the buffer"] = function()
  local buf = open_buffer("lua", { "local total = 1", "print(total)" })
  helpers.equal(2, #occurrences.find(buf, 0, 6))
  api.nvim_buf_set_lines(buf, -1, -1, false, { "print(total)" })
  helpers.equal(3, #occurrences.find(buf, 0, 6))
  api.nvim_buf_set_lines(buf, 0, -1, false, {})
  helpers.equal({}, occurrences.find(buf, 0, 0))
end

tests["a buffer without a parser has no answer"] = function()
  helpers.equal(nil, occurrences.find(open_buffer("", { "total" }), 0, 0))
  helpers.equal(nil, occurrences.find(open_buffer("unknown-language", { "total" }), 0, 0))
end

tests["every query fits its parser"] = function()
  local files = api.nvim_get_runtime_file("queries/*/references.scm", true)
  assert(#files > 0, "no queries were found")
  for _, file in ipairs(files) do
    local language = vim.fs.basename(vim.fs.dirname(file))
    if language ~= "ecma" and language ~= "jsx" then
      samples.require_parser(language)
      assert(vim.treesitter.query.get(language, "references"), language)
    end
  end
end

return tests
