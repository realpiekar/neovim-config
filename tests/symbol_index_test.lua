local helpers = require("helpers")
local kinds = require("symbols.kinds")
local replacing = require("replacing")
local rows = require("symbols.rows")
local search = require("symbols.store.search")
local update_runner = require("symbols.update_runner")
local manifests = require("symbols.store.manifest")
local symbols = require("symbols")

local tests = {}

vim.opt.rtp:append(vim.fn.stdpath("data") .. "/site")
vim.env.XDG_CACHE_HOME = vim.fn.tempname()

local function new_project(files)
  assert(vim.treesitter.language.add("python"), "the parser is not installed: python")
  local root = vim.fn.tempname()
  vim.fn.mkdir(root .. "/.git", "p")
  root = vim.uv.fs_realpath(root)
  for path, lines in pairs(files) do
    helpers.write(root .. "/" .. path, lines)
  end
  return root
end

local function wait_until_idle(root)
  assert(vim.wait(60000, function()
    return not symbols.status(root).indexing
  end, 5), "indexing did not end")
end

local function update(root)
  wait_until_idle(root)
  update_runner.check(root)
  wait_until_idle(root)
  assert(not symbols.status(root).problem, symbols.status(root).problem)
end

local function indexed(files)
  local root = new_project(files)
  update(root)
  return root
end

local function list(root)
  local texts = search.texts(manifests.directory(root), kinds.all_sections, {})
  return vim.tbl_map(function(line)
    local symbol = rows.parse(line)
    local container = symbol.container == "" and "" or symbol.container .. "."
    return ("%s %s%s %s:%d"):format(symbol.kind, container, symbol.name, symbol.path, symbol.row + 1)
  end, vim.split(table.concat(texts), "\n", { trimempty = true }))
end

tests["a definition is found by its exact name"] = function()
  local root = indexed({ ["src/billing.py"] = { "class Invoice:", "    def pay(self): pass", "", "def pay_all(): pass" } })
  helpers.equal({
    {
      name = "pay", kind = "method", container = "Invoice", path = "src/billing.py",
      row = 1, column = 8, end_column = 11, language = "python",
    },
  }, symbols.find("pay", { root = root }))
  helpers.equal({}, symbols.find("pa", { root = root }))
end

tests["every name of a large index can be found"] = function()
  local lines = {}
  for number = 1, 3000 do
    lines[number] = ("def name_%d(): pass"):format(number * 7919 % 3001)
  end
  local root = indexed({ ["many.py"] = lines })
  for number = 1, 3000, 97 do
    helpers.equal(1, #symbols.find("name_" .. number, { root = root }))
  end
  helpers.equal({}, symbols.find("name_3001", { root = root }))
  helpers.equal({}, symbols.find("a", { root = root }))
  helpers.equal({}, symbols.find("z", { root = root }))
end

tests["types come first and tests last"] = function()
  local source = { "RATE = 1", "def pay(): pass", "class Zebra:", "    def run(self): pass" }
  local root = indexed({ ["tests/test_pay.py"] = source, ["pay.py"] = source })
  helpers.equal({
    "class Zebra pay.py:3", "function pay pay.py:2", "method Zebra.run pay.py:4", "constant RATE pay.py:1",
    "class Zebra tests/test_pay.py:3", "function pay tests/test_pay.py:2", "method Zebra.run tests/test_pay.py:4",
    "constant RATE tests/test_pay.py:1",
  }, list(root))
end

tests["ignored, foreign and generated files are left out"] = function()
  local source = { "class Hidden: pass" }
  local root = indexed({
    [".gitignore"] = { "out/" },
    ["out/a.py"] = source, ["node_modules/a.py"] = source, [".git/a.py"] = source, ["env/pyvenv.cfg"] = {},
    ["env/lib/a.py"] = source, ["api_pb2.py"] = source, ["generated.py"] = { "# @generated", source[1] },
    ["large.py"] = { source[1], ("# %s"):format(("x"):rep(99)):rep(12000, "\n") },
    ["minified.js"] = { "class Hidden {}" .. (";a=1"):rep(2000) },
    ["notes.txt"] = source, ["app.py"] = { "class Shown: pass" },
    ["bin/tool"] = { "#!/usr/bin/env python3", "class Tool: pass" },
  })
  helpers.equal({ "class Shown app.py:1", "class Tool bin/tool:2" }, list(root))
end

tests["changed, renamed and removed files are noticed"] = function()
  local root = indexed({
    ["a.py"] = { "class First: pass" }, ["b.py"] = { "class Second: pass" }, ["c.py"] = { "class Third: pass" },
  })
  helpers.write(root .. "/a.py", { "", "class First: pass", "class Fresh: pass" })
  assert(vim.uv.fs_rename(root .. "/b.py", root .. "/d.py"))
  assert(vim.uv.fs_unlink(root .. "/c.py"))
  update(root)
  helpers.equal({ "class First a.py:2", "class Fresh a.py:3", "class Second d.py:1" }, list(root))
  helpers.equal(3, symbols.status(root).symbols)
  helpers.equal(2, symbols.status(root).files)
end

tests["many small updates give the same list as a fresh index"] = function()
  local files = {}
  for number = 1, 400 do
    files[("part_%d.py"):format(number)] = vim.split(("class Part_%d: pass\n"):format(number):rep(40), "\n")
  end
  local root = indexed(files)
  for number = 1, 12 do
    helpers.write(("%s/part_%d.py"):format(root, number), { "", ("class Changed_%d: pass"):format(number % 5) })
    assert(vim.uv.fs_unlink(("%s/part_%d.py"):format(root, 100 + number)))
    update(root)
  end
  local updated = list(root)
  vim.fs.rm(manifests.directory(root), { recursive = true })
  update(root)
  helpers.equal(list(root), updated)
end

local function check_repair(root, damaged_path)
  vim.fn.writefile({ '{"segments": [{"id": "../../x"}]}' }, damaged_path)
  helpers.equal({}, symbols.find("First", { root = root }))
  update(root)
  helpers.equal({ "class First a.py:1" }, list(root))
end

tests["a damaged cache is built again"] = function()
  local root = indexed({ ["a.py"] = { "class First: pass" } })
  local directory = manifests.directory(root)
  check_repair(root, directory .. "/manifest.json")
  check_repair(root, manifests.segment_path(directory, manifests.read(directory).segments[1].id))
end

tests["the first question starts the indexing and listeners hear about the rows"] = function()
  local root = new_project({ ["a.py"] = { "class First: pass" } })
  local found = {}
  local listener = vim.api.nvim_create_autocmd("User", {
    pattern = "SymbolsChanged",
    callback = function(event)
      if event.data.root == root and event.data.rows_changed then
        found = symbols.find("First", { root = root })
      end
    end,
  })
  helpers.equal({}, symbols.find("First", { root = root }))
  vim.wait(20000, function()
    return found[1] ~= nil
  end, 5)
  vim.api.nvim_del_autocmd(listener)
  helpers.equal("a.py", found[1] and found[1].path)
end

tests["a question that only reads does not start the indexing"] = function()
  local root = new_project({ ["pay.py"] = { "def pay(): pass" } })
  local started = 0
  replacing.with_values(update_runner, { check_later = function() started = started + 1 end }, function()
    helpers.equal({}, symbols.find("pay", { root = root, only_reads = true }))
    helpers.equal(0, started)
    symbols.find("pay", { root = root })
    helpers.equal(1, started)
  end)
end

tests["the home folder is not indexed"] = function()
  local home = vim.env.HOME
  vim.env.HOME = vim.fs.dirname(new_project({}))
  update_runner.check(vim.env.HOME)
  local indexing = symbols.status(vim.env.HOME).indexing
  vim.env.HOME = home
  helpers.equal(false, indexing)
end

return tests
