local helpers = require("helpers")
local lists = require("ui.search.everywhere.ranking.list")
local queries = require("ui.search.everywhere.ranking.query")
local rank = require("ui.search.everywhere.ranking.rank")
local tests = {}

local function list_of(paths)
  local list = lists.new()
  for _, path in ipairs(paths) do
    lists.add(list, path)
  end
  return list
end

local function search(text, paths, bonus)
  local list = list_of(paths)
  return vim.tbl_map(function(index)
    return list.text[index]
  end, rank.search(list, queries.parse(text), bonus))
end

local function assert_first(expected, text, others, bonus)
  for _, paths in ipairs({ vim.list_extend({ expected }, others), vim.list_extend(vim.deepcopy(others), { expected }) }) do
    helpers.equal(expected, search(text, paths, bonus)[1])
  end
end

local function marked(text, path)
  local list = list_of({ path })
  local marks = rank.marks(queries.parse(text), list, 1)
  return (path:gsub("()(.)", function(at, character)
    return marks[at] and character:upper() or "."
  end))
end

tests["the exact name wins over longer names, whatever their folders are"] = function()
  assert_first("src/very/deep/folder/Ticket.ts", "Ticket", { "Ticket/TicketCard.ts", "ticket/list.ts", "src/TicketCard.ts" })
  assert_first("src/very/deep/folder/Ticket.ts", "ticket.ts", { "TicketCard.ts", "a/myticket.ts" })
end

tests["a match in the name wins over a match in the folders"] = function()
  assert_first("lib/deep/down/reporting.py", "report", { "report/a.py", "report/report/b.py" })
end

tests["capital letters and starts of words are enough"] = function()
  assert_first("app/UserService.ts", "usrSvc", { "app/usersavecard.ts", "u/s/r/s/v/c.ts" })
  assert_first("app/user_service.py", "us", { "app/bus.py", "app/focus.py" })
  assert_first("app/BlockManager.scala", "BlkMgr", { "app/BlockDataManager.scala", "app/BlockManagerSuite.scala" })
end

tests["words match in any order"] = function()
  assert_first("contrib/admin/options.py", "options admin", { "contrib/admin/filters.py", "docs/options.py" })
  assert_first("contrib/admin/options.py", "admin options", { "contrib/admin/filters.py", "docs/options.py" })
end

tests["words that spell a whole name find it"] = function()
  assert_first("src/appState.ts", "app state", { "src/app/appStateHooks.ts", "app/state/language.ts" })
end

tests["a folder in front of a slash belongs to the path"] = function()
  assert_first("kernel/sched/core.c", "sched/core", { "kernel/sched/core_sched.c", "sched/x/core.c", "kernel/core.c" })
  helpers.equal({ "forms/fields.py", "forms/models.py" }, search("forms/", { "forms/models.py", "a/b.py", "forms/fields.py" }))
end

tests["files named after their role are found by their folder"] = function()
  assert_first("django/forms/__init__.py", "forms", { "django/forms/fields.py", "tests/reforms/check.py" })
  assert_first("src/Stats/index.tsx", "Stats", { "src/Stats/Angle.tsx", "src/Stats/utils.ts" })
  assert_first("django/http/__init__.py", "http init", { "django/http/request.py", "django/__init__.py" })
end

tests["sources come before their tests unless the query asks for tests"] = function()
  assert_first("src/flip.ts", "fli", { "src/flip.test.ts", "tests/flip.ts" })
  assert_first("src/flip.test.ts", "flip test", { "src/flip.ts", "tests/data/x.ts" })
end

tests["often used files move up but never above an exact name"] = function()
  helpers.equal("b/report_two.lua", search("report", { "a/report_one.lua", "b/report_two.lua" }, { ["b/report_two.lua"] = 120 })[1])
  assert_first("deep/report.lua", "report", { "a/report_two.lua" }, { ["a/report_two.lua"] = 120 })
end

tests["a word inside another word of the query looks for its own place"] = function()
  assert_first("core/util/Utils.scala", "util Utils", { "sql/errors/utils.py", "a/JavaUtils.scala" })
end

tests["operators exclude, anchor and join words"] = function()
  local paths = { "src/one.lua", "src/two.lua", "test/one.lua", "one/src.txt" }
  helpers.equal({ "src/one.lua" }, search("one !test !txt", paths))
  helpers.equal({ "one/src.txt" }, search("one txt$", paths))
  helpers.equal({ "test/one.lua" }, search("^test", paths))
  helpers.equal({ "src/one.lua", "src/two.lua", "test/one.lua" }, search("one.lua | two", paths))
end

tests["a line and a column after the name are kept apart"] = function()
  local function place(text)
    local query = queries.parse(text)
    return { query.terms[1].text, query.line, query.column }
  end
  helpers.equal({ "app.ts", 12, 5 }, place("App.ts:12:5"))
  helpers.equal({ "app.ts", 12 }, place("App.ts:12"))
  helpers.equal({ "app.ts" }, place("App.ts:"))
end

tests["a pasted path inside the project becomes relative"] = function()
  helpers.equal("src/a.ts", queries.parse("/work/project/src/a.ts", "/work/project").terms[1].text)
  helpers.equal("src/a.ts", queries.parse("./src/a.ts", "/work/project").terms[1].text)
end

tests["the letters that match are marked in the name first"] = function()
  helpers.equal("........US......", marked("us", "app/usr/user_svc"))
  helpers.equal("....U....SVC", marked("usvc", "app/user_svc"))
  helpers.equal("ADMIN.OPTIONS...", marked("options admin", "admin/options.py"))
end

tests["an empty query lists the shortest paths first"] = function()
  helpers.equal({ "b", "aa", "a/long/path" }, search("", { "a/long/path", "aa", "b" }))
end

tests["many equal results are cut to the shortest ones"] = function()
  local paths = {}
  for index = 1, 3000 do
    paths[index] = ("x"):rep(3000 - index) .. "/same"
  end
  local found = search("same", paths)
  helpers.equal(1000, #found)
  helpers.equal("/same", found[1])
end

return tests
