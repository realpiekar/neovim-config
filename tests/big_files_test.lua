local big_file_mode = require("ui.big_file_mode")
local child_editor = require("child_editor")
local editor = require("editor")
local helpers = require("helpers")
local api = vim.api
local tests = {}

vim.cmd("filetype on")
big_file_mode.setup()

local function file(name, lines)
  local path = vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h")) .. "/" .. name
  helpers.write(path, lines)
  return path
end

local function open(path)
  vim.cmd("silent edit! " .. vim.fn.fnameescape(path))
  return api.nvim_get_current_buf()
end

local function open_big(path)
  return editor.with_messages(function(notices)
    local buf = open(path)
    helpers.equal("bigfile", vim.bo[buf].filetype)
    big_file_mode.config.setup({ buf = buf, ft = "sql" })
    editor.wait_for("notice", function()
      return #notices > 0
    end)
  end)
end

local function with_folds_by_expression(action)
  local method, expression = vim.go.foldmethod, vim.go.foldexpr
  vim.cmd("set foldmethod=expr foldexpr=0")
  local ok, problem = pcall(action)
  vim.cmd.enew()
  vim.o.foldmethod, vim.o.foldexpr = method, expression
  assert(ok, problem)
end

local function in_child(action)
  child_editor.with_screen({}, function(child)
    child:run([[
      vim.opt.rtp:append(...)
      vim.o.foldmethod, vim.o.foldexpr, vim.o.laststatus = "expr", "0", 2
      require("ui.big_file_mode").setup()
      require("snacks").setup({ bigfile = require("ui.big_file_mode").config })
      require("ui.status_line").setup()
      vim.api.nvim_create_autocmd("FileType", { callback = function(args) pcall(vim.treesitter.start, args.buf) end })
      notices = {}
      vim.notify = function(message) table.insert(notices, message) end
      function open_and_draw(path)
        vim.cmd.edit(path)
        vim.cmd.redraw()
        return vim.iter(vim.fn.range(1, vim.o.columns)):map(function(column)
          return vim.fn.screenstring(vim.o.lines - vim.o.cmdheight, column)
        end):join("")
      end
      function describe()
        local buf = vim.api.nvim_get_current_buf()
        return {
          filetype = vim.bo.filetype, syntax = vim.bo.syntax, is_parsed = vim.treesitter.highlighter.active[buf] ~= nil,
          folds = vim.tbl_map(function(win) return vim.wo[win].foldmethod end, vim.fn.win_findbuf(buf)),
          wrap = vim.wo.wrap, notices = #notices,
        }
      end
    ]], vim.fn.stdpath("data") .. "/lazy/snacks.nvim")
    action(child)
  end)
end

local function type_and_describe(child, keys)
  child:type(keys)
  child:settle()
  return child:run("return describe()")
end

local function write_later(path, lines)
  local modified = vim.uv.fs_stat(path).mtime.sec + 2
  helpers.write(path, lines)
  vim.uv.fs_utime(path, modified, modified)
end

local function change_on_disk(child, path, lines)
  write_later(path, lines)
  child:run("require('config.disk.reload').if_changed(vim.api.nvim_get_current_buf())")
  child:settle()
end

local minified = { "/* licence */", ("a=1;"):rep(3000) }
local ordinary = { ("a = 1;"):rep(200), "b = 2" }

tests["a file with an extremely long line is a big file"] = function()
  helpers.equal("bigfile", vim.bo[open(file("long.js", minified))].filetype)
end

tests["a short file with one long sentence is not a big file"] = function()
  helpers.equal("javascript", vim.bo[open(file("ordinary.js", ordinary))].filetype)
end

tests["a preview of a file keeps the type of the file"] = function()
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, minified)
  helpers.equal("javascript", vim.filetype.match({ buf = buf, filename = "/project/long.js" }))
end

tests["a big file is recognised again after a reload"] = function()
  local path = file("reloaded.js", minified)
  open(path)
  helpers.equal("bigfile", vim.bo[open(path)].filetype)
  vim.fn.writefile(ordinary, path)
  helpers.equal("javascript", vim.bo[open(path)].filetype)
end

local many_lines = vim.fn["repeat"]({ ("-"):rep(99) }, 17000)
local long_line = { "return '" .. ("a"):rep(12000) .. "'" }
local enormous_line = { "return '" .. ("a"):rep(210000) .. "'" }
local short_code = { "local a = 1", "return a" }

local function light(syntax, folds)
  return { filetype = "bigfile", syntax = syntax, is_parsed = false, folds = folds or { "manual" }, wrap = true, notices = 1 }
end

local function usual(notices)
  return { filetype = "lua", syntax = "", is_parsed = true, folds = { "expr" }, wrap = true, notices = notices }
end

for name, lines in pairs({ ["many lines"] = many_lines, ["a long line"] = long_line }) do
  tests["a file with " .. name .. " stays big when another program changes it"] = function()
    in_child(function(child)
      local path = file("log.lua", lines)
      child:run("open_and_draw(...)", path)
      child:settle()
      helpers.equal(light("lua"), child:run("return describe()"))
      change_on_disk(child, path, vim.list_extend({ "-- added" }, lines))
      helpers.equal("-- added", child:lines()[1])
      helpers.equal(light("lua"), child:run("return describe()"))
      assert(child:screen():find(" Lua ", 1, true), child:screen())
    end)
  end

  tests["a file that gets " .. name .. " from another program becomes big in all its windows"] = function()
    in_child(function(child)
      local path = file("growing.lua", short_code)
      child:run("open_and_draw(...) vim.cmd.split()", path)
      helpers.equal({ "expr", "expr" }, child:run("return describe().folds"))
      change_on_disk(child, path, lines)
      helpers.equal(light("lua", { "manual", "manual" }), child:run("return describe()"))
    end)
  end
end

tests["a big file that another program makes small gets everything back"] = function()
  in_child(function(child)
    local path = file("shrinking.lua", enormous_line)
    child:run("open_and_draw(...)", path)
    child:settle()
    helpers.equal(false, child:run("return describe().wrap"))
    change_on_disk(child, path, short_code)
    helpers.equal(usual(1), child:run("return describe()"))
    helpers.equal(vim.NIL, child:run("return vim.b.matchparen_timeout or vim.NIL"))
  end)
end

tests["a file that stays big keeps the options chosen in its window"] = function()
  in_child(function(child)
    local path = file("chosen.lua", long_line)
    child:run("open_and_draw(...) vim.cmd('setlocal nowrap foldmethod=indent')", path)
    change_on_disk(child, path, vim.list_extend({ "-- added" }, long_line))
    local state = child:run("return describe()")
    helpers.equal({ "bigfile", false, { "indent" } }, { state.filetype, state.wrap, state.folds })
    change_on_disk(child, path, short_code)
    state = child:run("return describe()")
    helpers.equal({ "lua", false, { "indent" } }, { state.filetype, state.wrap, state.folds })
  end)
end

tests["every window gets back the options it had before the file became big"] = function()
  in_child(function(child)
    local path = file("two_windows.lua", short_code)
    child:run("open_and_draw(...) vim.cmd('split | setlocal nowrap foldmethod=manual')", path)
    local options = [[
      return vim.tbl_map(function(win) return { vim.wo[win].wrap, vim.wo[win].foldmethod } end, vim.fn.win_findbuf(vim.fn.bufnr()))
    ]]
    local before = child:run(options)
    change_on_disk(child, path, enormous_line)
    helpers.equal({ { false, "manual" }, { false, "manual" } }, child:run(options))
    change_on_disk(child, path, short_code)
    helpers.equal(before, child:run(options))
  end)
end

tests["a big file split after opening folds in both windows when it becomes small"] = function()
  in_child(function(child)
    local path = file("split_later.lua", long_line)
    child:run("open_and_draw(...) vim.cmd.split()", path)
    change_on_disk(child, path, short_code)
    helpers.equal({ "expr", "expr" }, child:run("return describe().folds"))
  end)
end

tests["a big file that becomes small while hidden folds when it is shown again"] = function()
  in_child(function(child)
    local path, other = file("hidden.lua", long_line), file("other.lua", short_code)
    child:run("open_and_draw(...) hidden = vim.fn.bufnr()", path)
    child:run("open_and_draw(...)", other)
    write_later(path, short_code)
    child:run("require('config.disk.reload').if_changed(hidden) open_and_draw(...)", path)
    helpers.equal(usual(1), child:run("return describe()"))
  end)
end

local few_wide_lines = vim.fn["repeat"]({ ("-"):rep(199) }, 9000)

for name, lines in pairs({ ["many lines"] = few_wide_lines, ["a long line"] = long_line }) do
  tests["undoing a change from another program brings back the mode of a file with " .. name] = function()
    in_child(function(child)
      local path = file("undone.lua", lines)
      child:run("open_and_draw(...)", path)
      change_on_disk(child, path, short_code)
      helpers.equal("lua", child:run("return describe().filetype"))
      local undone = type_and_describe(child, "u")
      helpers.equal({ "bigfile", "lua", false, { "manual" } }, { undone.filetype, undone.syntax, undone.is_parsed, undone.folds })
      helpers.equal(usual(2), type_and_describe(child, "<C-r>"))
      helpers.equal("bigfile", type_and_describe(child, "u").filetype)
      helpers.equal("bigfile", type_and_describe(child, "ix<Esc>").filetype)
    end)
  end
end

tests["undoing the growth of a file gives its colors and folds back"] = function()
  in_child(function(child)
    local path = file("grown.lua", short_code)
    child:run("open_and_draw(...)", path)
    change_on_disk(child, path, long_line)
    helpers.equal("bigfile", child:run("return describe().filetype"))
    helpers.equal(usual(1), type_and_describe(child, "u"))
    helpers.equal("bigfile", type_and_describe(child, "<C-r>").filetype)
  end)
end

tests["a diff of a big file keeps its own folds and wrapping after a reload"] = function()
  in_child(function(child)
    local lines = vim.fn["repeat"]({ "local a = 1" }, 40)
    table.insert(lines, long_line[1])
    local path, other = file("compared.lua", lines), file("compared_with.lua", short_code)
    child:run([[
      vim.o.fillchars = "eob: "
      require("diff.split")
      open_and_draw(...)
      vim.cmd("silent vertical diffsplit " .. vim.fn.fnameescape(select(2, ...)))
      vim.cmd.wincmd("p")
    ]], path, other)
    child:settle()
    local options = "return { vim.wo.foldmethod, vim.wo.foldexpr, vim.wo.wrap }"
    local diff_options = { "expr", "v:lua.review_unified_foldexpr()", false }
    helpers.equal(diff_options, child:run(options))
    lines[1] = "local b = 1"
    change_on_disk(child, path, lines)
    helpers.equal("bigfile", child:run("return describe().filetype"))
    helpers.equal(diff_options, child:run(options))
    change_on_disk(child, path, short_code)
    helpers.equal("lua", child:run("return describe().filetype"))
    helpers.equal(diff_options, child:run(options))
    child:run("vim.cmd.only()")
    child:settle()
    helpers.equal({ "expr", "0", true }, child:run(options))
  end)
end

tests["a file opened again after it has become small folds and wraps again"] = function()
  in_child(function(child)
    local path = file("reopened.lua", enormous_line)
    child:run("open_and_draw(...)", path)
    child:settle()
    helpers.write(path, short_code)
    child:run("vim.cmd('edit!')")
    helpers.equal(usual(1), child:run("return describe()"))
  end)
end

tests["the status line names the language of a big file from the first draw"] = function()
  in_child(function(child)
    local function check(path, expected)
      local first = child:run("return open_and_draw(...)", path)
      assert(first:find(" " .. expected .. " ", 1, true), first)
      child:settle()
      assert(child:screen():find(" " .. expected .. " ", 1, true), child:screen())
    end
    check(file("first.lua", long_line), "Lua")
    check(file("enormous.lua", enormous_line), "Lua")
    check(file("script", { "#!/bin/bash", long_line[1] }), "Shell")
    check(file("long.md", { ("word "):rep(3000) }), "Markdown")
  end)
end

tests["a small script without an extension keeps the name of its language when it grows"] = function()
  in_child(function(child)
    local path = file("growing_script", { "#!/bin/bash", "echo 1" })
    assert(child:run("return open_and_draw(...)", path):find(" Shell ", 1, true))
    change_on_disk(child, path, { "#!/bin/bash", long_line[1] })
    helpers.equal(light("sh"), child:run("return describe()"))
    assert(child:screen():find(" Shell ", 1, true), child:screen())
  end)
end

tests["folds are not computed in a big file and the next file has them again"] = function()
  with_folds_by_expression(function()
    open_big(file("folds.sql", minified))
    helpers.equal("manual", vim.wo.foldmethod)
    open(file("next.js", ordinary))
    helpers.equal("expr", vim.wo.foldmethod)
  end)
end

tests["folds are off before a file above the limit is read"] = function()
  local line = ("x"):rep(99)
  local path = file("many_lines.sql", vim.fn["repeat"]({ line }, 17000))
  with_folds_by_expression(function()
    local while_reading
    api.nvim_create_autocmd("BufReadPost", { once = true, callback = function()
      while_reading = vim.wo.foldmethod
    end })
    open(path)
    helpers.equal("manual", while_reading)
  end)
end

tests["only a line of enormous length turns wrapping and colors off"] = function()
  open_big(file("wrapped.sql", minified))
  assert(vim.wo.wrap and vim.bo.syntax == "sql")
  open_big(file("enormous.sql", { ("a=1;"):rep(60000) }))
  assert(not vim.wo.wrap and vim.bo.syntax == "")
  open(file("after.js", ordinary))
  assert(vim.wo.wrap)
end

tests["a big file shown in another window is relaxed there too"] = function()
  with_folds_by_expression(function()
    open_big(file("twice.sql", minified))
    local buf = api.nvim_get_current_buf()
    vim.cmd.tabnew()
    api.nvim_win_set_buf(0, buf)
    helpers.equal("manual", vim.wo.foldmethod)
    vim.cmd.tabclose()
  end)
end

tests["the notice names the file and fits in one line"] = function()
  local notices = open_big(file(("long_name_"):rep(12) .. ".sql", minified))
  helpers.equal(1, #notices)
  assert(vim.startswith(notices[1], "Big file: long_name_"), notices[1])
  assert(vim.fn.strdisplaywidth(notices[1]) <= vim.o.columns - 12 and not notices[1]:find("\n"))
end

tests["names under the cursor are not looked up in a big file"] = function()
  local names = require("ui.references.places")
  assert(names.holds_code(open(file("small.js", ordinary))))
  assert(not names.holds_code(open(file("big.js", minified))))
end

tests["Git is not asked about a big file"] = function()
  local git_changes = require("git.changes")
  local big_path, small_path = file("asked/big.js", minified), file("asked_too/small.js", ordinary)
  local find_repo, asked = git_changes.repo, {}
  git_changes.repo = function(directory)
    asked[#asked + 1] = directory
    return find_repo(directory)
  end
  require("diff.signs").setup()
  open(big_path)
  vim.cmd.split()
  open(small_path)
  local ok, problem = pcall(editor.wait_for, "question about the small file", function()
    return vim.list_contains(asked, vim.fs.dirname(small_path))
  end)
  git_changes.repo = find_repo
  vim.cmd.close()
  assert(ok, problem)
  assert(not vim.list_contains(asked, vim.fs.dirname(big_path)), "asked about the big file")
end

return tests
