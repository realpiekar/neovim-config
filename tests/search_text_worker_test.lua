local background_nvim = require("background_nvim")
local helpers = require("helpers")
local leftovers = require("leftovers")
local cut = require("ui.search.text.worker.cut")
local order = require("ui.search.text.worker.order")

local tests = {}

local worker = vim.api.nvim_get_runtime_file("scripts/search_text.lua", false)[1]
local no_colors = { name = "", muted = "", match = "", on = "", reset = "" }

local function sample_project()
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/.gitignore", { "*.log", "!keep.log" })
  helpers.write(dir .. "/a_test.lua", { "token" })
  helpers.write(dir .. "/package-lock.json", { "token" })
  helpers.write(dir .. "/src/one.lua", { "  local token = 1", "return token" })
  helpers.write(dir .. "/src/two.lua", { "foo(token)" })
  helpers.write(dir .. "/keep.log", { "token" })
  helpers.write(dir .. "/skipped.log", { "token" })
  return dir
end

local function worker_command(dir, typed, changes)
  local folder = vim.fn.tempname()
  local request = vim.tbl_deep_extend("force", {
    cwd = dir, scope = vim.empty_dict(), recent = {}, unsaved = vim.empty_dict(), switches = {},
    layout = "grouped", columns = 80, colors = no_colors, most_lines = 1000, most_lines_in_file = 100,
    icons = folder .. "/icons", status = folder .. "/status", live_query = folder .. "/live_query",
    changed_list = folder .. "/changed_list",
  }, changes or {})
  helpers.write(folder .. "/request", { vim.json.encode(request) })
  return background_nvim.command({ "-u", "NONE", "-i", "NONE", "-l", worker, folder .. "/request", typed }), request
end

local function search(dir, typed, changes)
  local command, request = worker_command(dir, typed, changes)
  local result = vim.system(command, { text = true }):wait()
  helpers.equal({ 0, "" }, { result.code, result.stderr })
  local entries = vim.split(result.stdout, "\0", { trimempty = true })
  return entries, vim.fn.readblob(request.status)
end

local function places(entries)
  return vim.tbl_map(function(entry)
    return entry:match("^(.-:%d+):")
  end, entries)
end

tests["matches are grouped under their file, source before tests and lock files"] = function()
  local entries, status = search(sample_project(), "token")
  helpers.equal({
    "keep.log:1:1:\tkeep.log    1\n    1 \ttoken",
    "src/one.lua:1:9:\tone.lua  src  2\n    1 \tlocal token = 1",
    "src/one.lua:2:8:\t    2 \treturn token",
    "src/two.lua:1:5:\ttwo.lua  src  1\n    1 \tfoo(token)",
    "a_test.lua:1:1:\ta_test.lua    1\n    1 \ttoken",
    "package-lock.json:1:1:\tpackage-lock.json    1\n    1 \ttoken",
  }, entries)
  helpers.equal("6 matches in 5 files", status)
end

tests["recent files come first and only once"] = function()
  local entries = search(sample_project(), "token", { recent = { "src/two.lua", "a_test.lua", "gone.lua" } })
  helpers.equal(
    { "src/two.lua:1", "a_test.lua:1", "keep.log:1", "src/one.lua:1", "src/one.lua:2", "package-lock.json:1" },
    places(entries)
  )
end

tests["a filter hides everything else and is shown"] = function()
  local entries, status = search(sample_project(), "token -- *.log", { recent = { "src/two.lua" } })
  helpers.equal({ "keep.log:1" }, places(entries))
  helpers.equal("1 match in 1 file   Files  *.log ", status)
end

tests["the query is plain text until the regex switch is on"] = function()
  local dir = sample_project()
  helpers.equal({ "src/two.lua:1" }, places((search(dir, "foo("))))
  local entries, status = search(dir, "foo(", { switches = { regex = true } })
  helpers.equal({}, entries)
  helpers.equal("Not a valid regular expression: unclosed group", status)
  helpers.equal({ "src/two.lua:1" }, places((search(dir, "^foo\\(", { switches = { regex = true } }))))
end

tests["case and whole words are separate switches"] = function()
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/a.txt", { "Token", "token", "tokens" })
  helpers.equal(3, #search(dir, "token"))
  helpers.equal(1, #search(dir, "Token"))
  helpers.equal(2, #search(dir, "token", { switches = { case = true } }))
  helpers.equal(2, #search(dir, "token", { switches = { word = true } }))
end

tests["calm messages replace results"] = function()
  local dir = sample_project()
  local entries, status = search(dir, "")
  helpers.equal({}, entries)
  assert(vim.startswith(status, "Type to search."), status)
  helpers.equal("No matches", select(2, search(dir, "missing")))
  helpers.equal("No files to search", select(2, search(dir, "token", { scope = { files = {} } })))
end

tests["the changed files are asked from Git"] = function()
  local dir = sample_project()
  helpers.commit(dir, "Start")
  helpers.write(dir .. "/src/two.lua", { "token", "token" })
  helpers.write(dir .. "/new file.lua", { "token" })
  local entries = search(dir, "token", { scope = { changed = true } })
  helpers.equal({ "src/two.lua:1", "src/two.lua:2", "new file.lua:1" }, places(entries))
end

tests["the text of an unsaved buffer keeps its number"] = function()
  local dir, copy = sample_project(), vim.fn.tempname()
  helpers.write(copy, { "one", "", "token" })
  local entries, status = search(dir, "", {
    scope = { files = { copy } }, unsaved = { [copy] = { name = "src/two.lua", entry_prefix = "[7] " } },
    layout = "one_file", lists_all_lines = true,
  })
  helpers.equal({ "[7] src/two.lua:1:1:\t    1 \tone", "[7] src/two.lua:2:1:\t    2 \t", "[7] src/two.lua:3:1:\t    3 \ttoken" }, entries)
  helpers.equal("3 lines", status)
end

tests["the number of results is limited"] = function()
  local dir = helpers.empty_repo()
  for index = 1, 20 do
    helpers.write(("%s/%02d.txt"):format(dir, index), vim.split(("token\n"):rep(9) .. "token", "\n"))
  end
  local entries, status = search(dir, "token", { most_lines = 25, most_lines_in_file = 5 })
  helpers.equal(25, #entries)
  helpers.equal("25+ matches in 5 files", status)
end

tests["one row per match names the file first"] = function()
  local entries = search(sample_project(), "foo", { layout = "single" })
  helpers.equal({ "src/two.lua:1:1:\ttwo.lua:1 src                \tfoo(token)" }, entries)
end

tests["a finished search leaves nothing in the temporary folder"] = function()
  helpers.equal({}, leftovers.of((worker_command(sample_project(), "token -- *.lua", { recent = { "src/two.lua" } }))))
end

tests["a search killed by the next key leaves nothing in the temporary folder"] = function()
  local programs = vim.fn.tempname()
  helpers.write(programs .. "/rg", { "#!/bin/sh", ("touch '%s/started'"):format(programs), "exec sleep 60" })
  vim.uv.fs_chmod(programs .. "/rg", tonumber("755", 8))
  helpers.equal({}, leftovers.of((worker_command(sample_project(), "token -- *.lua")), {
    env = { PATH = programs .. ":" .. vim.env.PATH },
    kill_when = function()
      return vim.uv.fs_stat(programs .. "/started") ~= nil
    end,
  }))
end

tests["a long line is cut around its match"] = function()
  local parts = { { text = "  " .. ("a"):rep(100) }, { text = "token", matched = true }, { text = ("b"):rep(100) } }
  local kept = cut.around_match(parts, 40)
  helpers.equal("…" .. ("a"):rep(12), kept[1].text)
  helpers.equal({ text = "token", matched = true }, kept[2])
  helpers.equal("…", vim.fn.strcharpart(kept[3].text, vim.fn.strchars(kept[3].text) - 1))
  helpers.equal(40, vim.fn.strdisplaywidth(kept[1].text .. kept[2].text .. kept[3].text))
end

tests["files are sorted into source, tests and generated"] = function()
  local files = vim.tbl_map(function(path)
    return { path = path }
  end, {
    "vendor/a.go", "app.min.js", "src/LoginTest.java", "spec/a.rb", "src/latest.lua", "api_test.go", "src/contest.py", "Cargo.lock",
  })
  local source, other = order.source_and_other(order.sort(files))
  local function paths(sorted)
    return vim.tbl_map(function(file)
      return file.path
    end, sorted)
  end
  helpers.equal({ "src/contest.py", "src/latest.lua" }, paths(source))
  helpers.equal({ "api_test.go", "spec/a.rb", "src/LoginTest.java", "app.min.js", "Cargo.lock", "vendor/a.go" }, paths(other))
end

return tests
