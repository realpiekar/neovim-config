local helpers = require("helpers")
local bar = require("ui.terminal.bar")
local notifications = require("ui.terminal.notifications")
local quitting = require("ui.terminal.quitting")
local shells = require("ui.terminal.shells")
local terminal_links = require("ui.terminal_links")
local parse = require("ui.terminal_links.parse")
local equal = helpers.equal
local tests = {}

local function visible_text(line, columns)
  return vim.trim(vim.api.nvim_eval_statusline(line, { maxwidth = columns }).str)
end

local function handlers_in(line)
  local found = {}
  for id, name in line:gmatch("%%(%d*)@on_([%l_]+)@") do
    found[#found + 1] = name .. (id ~= "" and " " .. id or "")
  end
  return found
end

local function tabs(count)
  local list = {}
  for id = 1, count do
    list[id] = { id = id, buf = 100 + id, name = "sh", unread = false }
  end
  return list
end

local function links_on(text, clicked)
  local links = parse.links_at(text, assert(text:find(clicked, 1, true)))
  return vim.tbl_map(function(link)
    return link.path .. (link.line and " line " .. link.line or "") .. (link.col and " column " .. link.col or "")
  end, links)
end

local function has_link(text, clicked, expected)
  local links = links_on(text, clicked)
  assert(vim.tbl_contains(links, expected), ("no %q among %s"):format(expected, vim.inspect(links)))
end

local function address_on(text, clicked)
  return parse.address_at(text, assert(text:find(clicked, 1, true)))
end

local function follow(text, clicked, problem)
  local opened, warned = {}, {}
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { text })
  vim.api.nvim_win_set_cursor(0, { 1, assert(text:find(clicked, 1, true)) - 1 })
  local open, snacks = vim.ui.open, _G.Snacks
  vim.ui.open = function(address)
    opened[#opened + 1] = address
    return nil, problem
  end
  _G.Snacks = { notifier = { notify = function(message)
    warned[#warned + 1] = message
  end } }
  local ok, failure = pcall(terminal_links.open_under_cursor)
  vim.ui.open, _G.Snacks = open, snacks
  assert(ok, failure)
  return opened, warned
end

tests["the bar lists terminals with their click areas"] = function()
  local list = tabs(2)
  list[2].name, list[2].unread = "50%", true
  local line = bar.winbar(list, 101, 80, "on_")
  equal("1 sh ×  2 50% ● ×  +", visible_text(line, 80))
  equal({ "click_tab 1", "click_close 1", "click_tab 2", "click_close 2", "click_new 0", "click_bar" }, handlers_in(line))
  assert(vim.startswith(line, "%#TabLineSel#%1@"))
end

tests["the bar without terminals offers a new one"] = function()
  equal("+", visible_text(bar.winbar({}, 1, 80, "on_"), 80))
end

tests["a narrow bar keeps the active terminal and marks hidden ones"] = function()
  local line = bar.winbar(tabs(5), 103, 25, "on_")
  equal("‹  3 sh ×  4 sh ×  ›  +", visible_text(line, 25))
  equal({ "click_marker 2", "click_marker 5" }, vim.tbl_filter(function(name)
    return vim.startswith(name, "click_marker")
  end, handlers_in(line)))
end

tests["the status line counts terminals and shows unread output"] = function()
  local list = tabs(2)
  equal({ text = " Terminal ", click = "on_click_toggle" }, bar.item({}, "on_"))
  equal(" Terminal (2) ", bar.item(list, "on_").text)
  list[1].unread = true
  equal(" ● Terminal (2) ", bar.item(list, "on_").text)
end

tests["quit commands are recognised in a command line"] = function()
  equal({ name = "qall", forced = false }, quitting.parse("qa"))
  equal({ name = "quit", forced = true }, quitting.parse("wa | q!"))
  equal(nil, quitting.parse("write"))
end

tests["terminal notifications carry a text and a source"] = function()
  equal({ "built", "make" }, { notifications.parse("\27]777;notify;make;built") })
  equal({ "make", "" }, { notifications.parse("\27]777;notify;make") })
  equal({ "ready", "" }, { notifications.parse("\27]9;ready") })
  equal({}, { notifications.parse("\27]9;4;50") })
  equal({}, { notifications.parse("\27]2;title") })
end

tests["a link has a line and a column"] = function()
  has_link("src/a.lua:12:5: unexpected symbol", "a.lua", "src/a.lua line 12 column 5")
  has_link("see (docs/a.md#L7) there", "docs", "docs/a.md line 7")
  has_link("at src/a.lua:12.", "src", "src/a.lua line 12")
end

tests["a colon without a number stays in the path"] = function()
  equal({ "C:x/a.lua", "C:x/a.lua", "C:x/a.lua" }, links_on("C:x/a.lua", "a.lua"))
  has_link("error: src/a.lua: missing", "src", "src/a.lua")
end

tests["a quoted path keeps its spaces"] = function()
  has_link('open "my notes/a file.md:3" now', "a file", "my notes/a file.md line 3")
  has_link("open 'my notes/a file.md' now", "notes", "my notes/a file.md")
  assert(not vim.tbl_contains(links_on("open my notes/a.md", "notes"), "my notes/a.md"))
end

tests["brackets around a path are dropped"] = function()
  equal({ "[src/a.lua]", "src/a.lua", "src/a.lua" }, links_on("[src/a.lua]", "src"))
  has_link("import app/[id]/page.tsx", "page", "app/[id]/page.tsx")
end

tests["blank space and separators are not links"] = function()
  equal({}, parse.links_at("one two", 4))
  equal({ true, true, false }, { parse.is_separator("a |b", 2), parse.is_separator("a |b", 3), parse.is_separator("a |b", 4) })
end

tests["a web address keeps its full name and gets no line"] = function()
  for _, link in ipairs(parse.links_at("see https://example.com/a.lua now", 12)) do
    equal("https://example.com/a.lua", link.name)
    equal(nil, link.line)
  end
end

tests["a web address is recognised anywhere on it"] = function()
  local text = "see https://example.com/a.lua?b=1,2#c or http://localhost:5173/ now"
  equal("https://example.com/a.lua?b=1,2#c", address_on(text, "https"))
  equal("https://example.com/a.lua?b=1,2#c", address_on(text, "c or"))
  equal("http://localhost:5173/", address_on(text, "5173"))
  equal(nil, address_on(text, "see"))
  equal(nil, address_on(text, " or"))
end

tests["punctuation after a web address is dropped"] = function()
  for _, mark in ipairs({ ".", ",", ":", ";", "!", "?", "...", '"', "'", "`", ")", "]", "}", ").", ".)", '",' }) do
    equal("https://example.com/a", address_on("see https://example.com/a" .. mark .. " now", "example"))
  end
end

tests["brackets around a web address are dropped and its own ones stay"] = function()
  local article = "https://en.wikipedia.org/wiki/Lua_(programming_language)"
  for _, text in ipairs({ article, "(" .. article .. ")", "[" .. article .. "].", "[Lua](" .. article .. ")," }) do
    equal(article, address_on(text, "wiki/"))
    equal(article, address_on(text, "language"))
  end
  equal("http://[::1]:8080/", address_on("(http://[::1]:8080/)", "8080"))
  equal("https://example.com/b", address_on("[a](https://example.com/a)[b](https://example.com/b)", "com/b"))
end

tests["a web address wrapped over two rows is one address"] = function()
  local rows = { "see https://exam", "ple.com/a. Next" }
  equal("https://example.com/a", parse.address_at(parse.join_wrapped(rows, 1, 8, 16)))
  equal("https://example.com/a", parse.address_at(parse.join_wrapped(rows, 2, 3, 16)))
  equal(nil, parse.address_at(parse.join_wrapped(rows, 2, 12, 16)))
end

tests["a file path is not a web address"] = function()
  equal(nil, address_on("src/a.lua:12:3", "a.lua"))
  equal(nil, address_on("https/a.lua", "https"))
  equal(nil, address_on("starts with https://...", "https"))
end

tests["following a web address opens it and leaves the window alone"] = function()
  local windows = vim.api.nvim_list_wins()
  local opened, warned = follow("see (https://example.com/a).", "example")
  equal({ { "https://example.com/a" }, {} }, { opened, warned })
  equal(windows, vim.api.nvim_list_wins())
  equal({ "see (https://example.com/a)." }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
end

tests["a web address that cannot be opened is reported"] = function()
  local opened, warned = follow("https://example.com", "example", "no handler found")
  equal({ { "https://example.com" }, { "no handler found" } }, { opened, warned })
end

tests["wrapped rows are joined around the clicked one"] = function()
  local rows = { "short", "see src/na", "mes/a.lua:", "12 end", "next" }
  equal({ "see src/names/a.lua:12 end", 13 }, { parse.join_wrapped(rows, 3, 3, 10) })
  equal({ "short", 2 }, { parse.join_wrapped(rows, 1, 2, 10) })
  equal({ "", 1 }, { parse.join_wrapped({}, 1, 1, 10) })
end

tests["no terminal is listed while the plugin that opens them is not installed"] = function()
  local installed = Snacks
  Snacks = nil
  local ok, listed = pcall(shells.list)
  Snacks = installed
  equal({ true, {} }, { ok, listed })
end

return tests
