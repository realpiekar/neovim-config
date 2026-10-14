local editor = require("editor")
local helpers = require("helpers")
local parts = require("ui.status_line.parts")
local api, equal = vim.api, helpers.equal
local tests = {}

local function open(lines, filetype)
  editor.close_everything()
  api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.filetype = filetype or ""
  return api.nvim_get_current_buf()
end

local function part(name)
  return (parts[name](api.nvim_get_current_win(), api.nvim_get_current_buf()))
end

local function selected(keys)
  vim.cmd("normal! " .. vim.keycode(keys))
  local size = part("selection")
  vim.cmd("normal! " .. vim.keycode("<Esc>"))
  return size
end

local function padded_count(pattern, cursor)
  vim.fn.setreg("/", pattern)
  vim.v.hlsearch = 1
  api.nvim_win_set_cursor(0, cursor)
  part("search")
  vim.wait(200, function()
    return part("search") ~= nil
  end, 5)
  return part("search")
end

local function search(pattern, cursor)
  local count = padded_count(pattern, cursor)
  return count and vim.trim(count)
end

local function with_ignored_case(action)
  local ignorecase, smartcase = vim.o.ignorecase, vim.o.smartcase
  vim.o.ignorecase, vim.o.smartcase = true, true
  local ok, problem = pcall(action)
  vim.o.ignorecase, vim.o.smartcase = ignorecase, smartcase
  assert(ok, problem)
end

tests["a selection inside a line shows its characters"] = function()
  open({ "Zażółć gęślą" })
  equal({ "6 chars", "1 char" }, { selected("ggv5l"), selected("ggv") })
  equal(nil, part("selection"))
end

tests["a selection of several lines counts line breaks like a copied text"] = function()
  open({ "abc", "żółw", "", "end" })
  equal("2 lines, 5 chars", selected("gglvj"))
  equal("3 lines, 10 chars", selected("gg0Vjj"))
  equal("1 line, 1 char", selected("3GV"))
end

tests["a selected block counts what it holds"] = function()
  open({ "one1", "łąkaa", "a", "\ttab" })
  equal("2 lines, 4 chars", selected("gg0<C-v>jl"))
  equal("3 lines, 5 chars", selected("gg0<C-v>ljj"))
  equal("2 lines, 7 chars", selected("gg0l<C-v>j$"))
end

tests["characters of a very big selection are not counted"] = function()
  open(vim.fn["repeat"]({ ("x"):rep(1000) }, 600))
  equal({ "600 lines", "2 lines, 2002 chars" }, { selected("ggVG"), selected("ggVj") })
  open({ ("x"):rep(600 * 1024) })
  equal({ "1 line", "3 chars" }, { selected("ggV"), selected("gg$v2h") })
end

tests["the search shows which match the cursor is on"] = function()
  open({ "local total = 1", "total = total + 1", "return total" })
  equal("1 of 4", search("total", { 1, 6 }))
  equal("3 of 4", search("total", { 2, 12 }))
  equal("4 matches", search("total", { 2, 5 }))
  equal("4 matches", search("total", { 1, 0 }))
  equal("1 of 1", search("^total", { 2, 0 }))
end

tests["the search count keeps its width"] = function()
  open(vim.fn["repeat"]({ "word", "" }, 12))
  equal({ "   1 of 12", "  12 of 12", "12 matches" },
    { padded_count("word", { 1, 0 }), padded_count("word", { 23, 0 }), padded_count("word", { 2, 0 }) })
end

tests["the search count follows edits"] = function()
  local buf = open({ "word", "word" })
  equal("1 of 2", search("word", { 1, 0 }))
  api.nvim_buf_set_lines(buf, 1, 2, false, {})
  part("search")
  editor.wait_for("new count", function()
    return vim.trim(part("search") or "") == "1 of 1"
  end)
end

tests["the search count respects the case like the search does"] = function()
  with_ignored_case(function()
    open({ "Total total TOTAL" })
    equal({ "1 of 3", "1 of 1", "2 of 2" },
      { search("total", { 1, 0 }), search("Total", { 1, 0 }), search("\\CTotal\\|total", { 1, 7 }) })
  end)
end

tests["nothing is shown without a match, a search or in a big file"] = function()
  open({ "word" })
  equal(nil, search("absent", { 1, 0 }))
  equal(nil, search("\\(broken", { 1, 0 }))
  equal("1 of 1", search("word", { 1, 0 }))
  vim.v.hlsearch = 0
  equal(nil, part("search"))
  vim.bo.filetype = "bigfile"
  equal(nil, search("word", { 1, 0 }))
end

tests["the position counts characters and keeps its width"] = function()
  open(vim.fn["repeat"]({ "żółw" }, 120))
  local texts = {}
  for _, cursor in ipairs({ { 1, 0 }, { 9, 4 }, { 120, 6 } }) do
    api.nvim_win_set_cursor(0, cursor)
    texts[#texts + 1] = part("position")
  end
  equal({ "  1:1  ", "  9:3  ", "120:4  " }, texts)
end

tests["the language has a readable name"] = function()
  local names = {}
  for _, filetype in ipairs({ "lua", "cpp", "typescriptreact", "sh", "hocon", "made_up" }) do
    open({}, filetype)
    names[#names + 1] = part("language")
  end
  equal({ "Lua", "C++", "TypeScript JSX", "Shell", "HOCON", "Made up" }, names)
  open({}, "bigfile")
  vim.b.big_file_language = "json"
  equal("JSON", part("language"))
  open({})
  equal(nil, part("language"))
end

local function format_of(bytes)
  local path = vim.fn.tempname()
  local file = assert(io.open(path, "wb"))
  file:write(bytes)
  file:close()
  editor.edit(path)
  return { part("line_ending") or "", part("encoding") or "", part("final_newline") or "" }
end

tests["only an unusual format of the file is shown"] = function()
  equal({ "", "", "" }, format_of("żółw\n"))
  equal({ "", "", "" }, format_of(""))
  equal({ "CRLF", "", "" }, format_of("one\r\ntwo\r\n"))
  equal({ "", "", "No final newline" }, format_of("one"))
  equal({ "", "ISO-8859-1", "" }, format_of("caf\233\n"))
  equal({ "", "UTF-8 with BOM", "" }, format_of("\239\187\191one\n"))
  equal({ "", "UTF-16LE", "" }, format_of("\255\254a\0\n\0"))
end

tests["a missing newline is not shown when saving does not add it"] = function()
  format_of("one")
  vim.bo.fixendofline = false
  equal(nil, part("final_newline"))
end

tests["only indentation unusual in the language is shown"] = function()
  local function shown(filetype, lines)
    open(lines, filetype)
    return part("indentation") or "usual"
  end
  local two, four, tabs = { "a", "  b" }, { "a", "    b" }, { "a", "\tb" }
  equal({ "usual", "usual", "Tabs" }, { shown("lua", two), shown("lua", four), shown("lua", tabs) })
  equal({ "2 spaces", "usual" }, { shown("python", two), shown("python", four) })
  equal({ "2 spaces", "usual" }, { shown("go", two), shown("go", tabs) })
  equal("Tabs and spaces", shown("python", { "a", "\tb", "    c" }))
  equal({ "usual", "usual" }, { shown("python", { "a" }), shown("unknown", { "a", "   b", "\tc" }) })
  open(two, "bigfile")
  equal(nil, part("indentation"))
end

tests["the rules of the project decide what indentation is usual"] = function()
  open({ "a", "  b" }, "python")
  vim.bo.shiftwidth = 2
  vim.b.editorconfig = { indent_style = "space", indent_size = "2" }
  equal(nil, part("indentation"))
  vim.b.editorconfig = { indent_style = "tab" }
  equal("2 spaces", part("indentation"))
end

return tests
