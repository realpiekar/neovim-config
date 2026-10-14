local helpers = require("helpers")
local filters = require("ui.search.text.filter")
local query = require("ui.search.text.query")

local tests = {}

local function with_modules(stubs, run)
  local before = {}
  for name, module in pairs(stubs) do
    before[name] = package.loaded[name]
    package.loaded[name] = module
  end
  local ok, problem = pcall(run)
  for name in pairs(stubs) do
    package.loaded[name] = before[name]
  end
  assert(ok, problem)
end

local function without_rule_file(arguments)
  return vim.tbl_map(function(argument)
    return (argument:gsub("^(%-%-ignore%-file=).*", "%1RULES"))
  end, arguments)
end

local function arguments(options)
  return table.concat(without_rule_file(query.arguments(options)), " ")
end

local function sample_folder()
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/.gitignore", { "dist/", "*.log", "!keep.log" })
  helpers.write(dir .. "/src/app.js", { "const token = foo(1)" })
  helpers.write(dir .. "/src/api/client.ts", { "const Token = 2" })
  helpers.write(dir .. "/test/app.test.js", { "tokens" })
  helpers.write(dir .. "/dist/app.js", { "token" })
  helpers.write(dir .. "/keep.log", { "token" })
  helpers.write(dir .. "/odd [x] {y}/we ird#.js", { "token" })
  return dir
end

local function found_files(dir, options)
  options.cwd = dir
  local command = vim.list_extend({ "rg", "--files-with-matches", "--sort=path" }, query.arguments(options))
  local result = vim.system(command, { cwd = dir, text = true }):wait()
  assert(result.code < 2, result.stderr)
  local files = vim.split(result.stdout:gsub("%./", ""), "\n", { trimempty = true })
  return vim.tbl_filter(query.accepts(options), files)
end

tests["the filter stands after two dashes"] = function()
  helpers.equal({ "foo(", "*.js" }, { query.split("foo( -- *.js") })
  helpers.equal({ "a -- b", "js, ts" }, { query.split("a -- b -- js, ts ") })
  helpers.equal({ "foo", "" }, { query.split("foo --") })
  helpers.equal({ "--flag", "" }, { query.split("--flag") })
  helpers.equal({ "i--; j", "" }, { query.split("i--; j") })
end

tests["selected text with two dashes stays whole"] = function()
  helpers.equal("plain", query.protect("plain"))
  helpers.equal("a -- b", (query.split(query.protect("a -- b"))))
  helpers.equal("a --", (query.split(query.protect("a --"))))
end

tests["each option has its ripgrep argument"] = function()
  local base = "--no-config --hidden --glob=!.git --engine=auto "
  helpers.equal(base .. "--smart-case --fixed-strings --regexp foo( -- ./", arguments({ query = "foo(" }))
  helpers.equal(base .. "--case-sensitive --word-regexp --regexp a|b -- ./",
    arguments({ query = "a|b", case = true, word = true, regex = true }))
  helpers.equal(base .. "--smart-case --fixed-strings --regexp a --ignore-file=RULES -- ./",
    arguments({ query = "a", filter = "js" }))
  helpers.equal(base .. "--smart-case --fixed-strings --multiline --regexp a\nb -- ./", arguments({ query = "a↵b" }))
  helpers.equal(base .. "--smart-case --fixed-strings --regexp a -- src/api",
    arguments({ query = "a", cwd = "/work", scope = { folder = "/work/src/api" } }))
  helpers.equal(base .. "--smart-case --fixed-strings --regexp a -- a.lua /tmp/b.js",
    arguments({ query = "a", cwd = "/work", scope = { files = { "/work/a.lua", "/tmp/b.js" } } }))
  helpers.equal(base .. "--smart-case --fixed-strings --regexp a -- /tmp/b.js",
    arguments({ query = "a", cwd = "/work", filter = "js", scope = { files = { "/work/a.lua", "/tmp/b.js" } } }))
end

tests["there is nothing to search without files"] = function()
  helpers.equal(nil, query.arguments({ query = "a", scope = { files = {} } }))
  helpers.equal(nil, query.arguments({ query = "a", scope = { only = {} } }))
  helpers.equal(nil, query.arguments({ query = "a", filter = "ts", scope = { only = { "a.js" } } }))
end

tests["ignored files stay hidden behind a filter"] = function()
  local dir = sample_folder()
  helpers.equal({ "odd [x] {y}/we ird#.js", "src/app.js", "test/app.test.js" }, found_files(dir, { query = "token", filter = "*.js" }))
  helpers.equal({ "src/app.js", "test/app.test.js" }, found_files(dir, { query = "token", filter = "js, !odd" }))
  helpers.equal({ "keep.log" }, found_files(dir, { query = "token", filter = "*.log" }))
end

tests["filters accept endings, folders, names and exclusions"] = function()
  local dir = sample_folder()
  local function find(filter)
    return found_files(dir, { query = "token", filter = filter })
  end
  helpers.equal({ "src/api/client.ts" }, find("ts"))
  helpers.equal({ "src/api/client.ts" }, find(".ts"))
  helpers.equal({ "src/api/client.ts" }, find("src/api"))
  helpers.equal({ "src/api/client.ts" }, find("API/"))
  helpers.equal({ "src/api/client.ts" }, find("client"))
  helpers.equal({ "src/api/client.ts", "src/app.js" }, find("src !test"))
  helpers.equal({ "src/api/client.ts", "src/app.js" }, find("*.{js,ts},!test,!odd"))
  helpers.equal({ "keep.log", "odd [x] {y}/we ird#.js", "src/api/client.ts", "src/app.js" }, find("!test"))
end

tests["the search stays within the files of its scope"] = function()
  local dir = sample_folder()
  local only = { "odd [x] {y}/we ird#.js", "src/app.js", "dist/app.js" }
  helpers.equal({ "src/api/client.ts", "src/app.js" }, found_files(dir, { query = "token", scope = { folder = dir .. "/src" } }))
  helpers.equal({ "odd [x] {y}/we ird#.js", "src/app.js" }, found_files(dir, { query = "token", scope = { only = only } }))
  helpers.equal({ "dist/app.js", "odd [x] {y}/we ird#.js", "src/app.js" },
    found_files(dir, { query = "token", scope = { only = only, ignored = true } }))
end

tests["the matcher agrees with the rules"] = function()
  local matches = filters.matcher("js, src/api, !Test")
  helpers.equal({ true, true, true, false, false }, vim.tbl_map(matches, {
    "a.js", "deep/B.JS", "x/src/api/deep/file", "test/a.js", "readme.md",
  }))
  helpers.equal(true, filters.matcher("")("anything"))
end

tests["the filter is described in words"] = function()
  helpers.equal("js, *.{a,b}, not test", filters.describe("js,*.{a,b}  !test"))
end

tests["switches and queries survive a restart"] = function()
  local state_home = vim.env.XDG_STATE_HOME
  vim.env.XDG_STATE_HOME = vim.fn.tempname()
  local function restarted()
    package.loaded["ui.search.text.state"] = nil
    return require("ui.search.text.state")
  end
  local ok, problem = pcall(function()
    local state = restarted()
    helpers.equal({ case = false, word = false, regex = false }, state.switches())
    helpers.equal({}, state.queries())
    state.save_switch("word", true)
    for _, text in ipairs({ "one", "two", "", "one" }) do
      state.add_query(text)
    end
    helpers.equal({ case = false, word = true, regex = false }, restarted().switches())
    helpers.equal({ "two", "one" }, restarted().queries())
  end)
  vim.env.XDG_STATE_HOME = state_home
  package.loaded["ui.search.text.state"] = nil
  assert(ok, problem)
end

tests["results become a quickfix list"] = function()
  local mark = "<mark>"
  with_modules({ ["fzf-lua.utils"] = { nbsp = mark } }, function()
    local buf = vim.api.nvim_create_buf(true, false)
    require("ui.search.text.quickfix").open({
      "src/app.js:3:7:\t\27[1m app.js\27[0m\n  3 \tlocal \27[7mtoken\27[0m",
      ("[%d]%snotes:12:1:\t   12 \ttoken"):format(buf, mark),
      "",
    }, vim.fn.getcwd(), "Find in Files: token")
    local list = vim.fn.getqflist({ title = 1, items = 1 })
    helpers.equal("Find in Files: token", list.title)
    helpers.equal({ 2, 3, 7 }, { #list.items, list.items[1].lnum, list.items[1].col })
    helpers.equal("src/app.js", vim.fn.bufname(list.items[1].bufnr))
    helpers.equal(buf, list.items[2].bufnr)
    helpers.equal("quickfix", vim.bo.buftype)
    helpers.equal({ "src/app.js |    3| local token", "notes      |   12| token" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
    vim.cmd("cclose")
  end)
end

return tests
