local editor = require("editor")
local fzf_window = require("fzf_window")
local helpers = require("helpers")
local highlight = require("ui.todo.highlight")
local marker = require("ui.todo.marker")
local search = require("ui.todo.search")
local todo = require("ui.todo")
local with_values = require("replacing").with_values

local tests = {}

local function find(line, filetype)
  local found = marker.find(line, filetype or "")
  return found and { found.kind, found.column, found.text }
end

local function plain_row(found)
  return ("%s %s:%d:%d %s"):format(found.kind, found.path, found.line, found.column, found.text)
end

local function searched(directory)
  return helpers.await(function(done)
    search.start(directory, plain_row, done)
  end)
end

local function same(text)
  return text
end

local function with_picker(action)
  local picker = { written = {}, hidden = 0, ended = false }
  function picker.start()
    picker.opts.winopts.on_create()
    picker.ended = false
    picker.contents(nil, function(rows)
      if rows and #rows > 0 then
        table.insert(picker.written, rows)
      end
      picker.ended = picker.ended or rows == nil
    end)
  end
  function picker.wait_for_end()
    assert(vim.wait(20000, function()
      return picker.ended
    end, 5), "the list was not finished")
  end
  local modules = {
    ["fzf-lua"] = {
      fzf_exec = function(contents, opts)
        picker.contents, picker.opts = contents, opts
        picker.start()
      end,
      hide = function()
        picker.hidden = picker.hidden + 1
        picker.opts.winopts.on_close()
      end,
    },
    ["fzf-lua.config"] = { globals = { actions = { files = {} } } },
    ["fzf-lua.providers.grep"] = {},
    ["fzf-lua.utils"] = {
      nbsp = "|",
      ansi_from_hl = function(_, text)
        return text
      end,
      ansi_codes = { magenta = same, green = same },
    },
  }
  with_values(package.loaded, modules, function()
    editor.with_messages(function(messages)
      picker.messages = messages
      action(picker)
    end)
  end)
end

local function open_in(directory)
  local before = vim.fn.chdir(directory)
  todo.open()
  vim.fn.chdir(before)
end

tests["a marker is found behind every comment opener"] = function()
  helpers.equal({ "TODO", 4, "one" }, find("// TODO: one"))
  helpers.equal({ "FIXME", 6, "two" }, find("  -- FIXME two"))
  helpers.equal({ "REVIEW", 2, "three" }, find("#REVIEW:three"))
  helpers.equal({ "TODO", 5, "four" }, find("  * TODO: four"))
  helpers.equal({ "TODO", 4, "five" }, find(";; TODO five"))
  helpers.equal({ "TODO", 3, "six" }, find("% TODO six"))
  helpers.equal({ "TODO", 6, "seven" }, find("<!-- TODO: seven -->"))
  helpers.equal({ "TODO", 5, "eight" }, find("/** TODO: eight */ rest"))
  helpers.equal({ "TODO", 6, "nine" }, find("--[[ TODO nine"))
end

tests["a marker is found in a comment behind code"] = function()
  helpers.equal({ "TODO", 10, "one" }, find("run(); //TODO: one"))
  helpers.equal({ "FIXME", 12, "two" }, find("SELECT 1;--FIXME two"))
  helpers.equal({ "TODO", 20, "it's three" }, find("x = '#TODO' + y  # TODO it's three"))
  helpers.equal({ "TODO", 31, "four" }, find([[say("a \" // FIXME", 'b'); // TODO: four]]))
  helpers.equal({ "TODO", 24, "don't" }, find("fn name(x: &'a str) {//TODO: don't"))
  helpers.equal({ "TODO", 22, "six" }, find("/* five */ run(); // TODO: six"))
  helpers.equal({ "TODO", 10, "name it" }, find("open(/*  TODO: name it */ true)"))
end

tests["the author and the rest of the comment stay in the text"] = function()
  helpers.equal({ "TODO", 4, "(ann): one" }, find("// TODO(ann): one"))
  helpers.equal({ "FIXME", 4, "two" }, find("# [FIXME] two"))
  helpers.equal({ "FIXME", 9, "three" }, find("// TODO/FIXME: three"))
  helpers.equal({ "TODO", 18, "after the release" }, find("# drop the flag, TODO: after the release"))
  helpers.equal({ "TODO", 4, "" }, find("// TODO"))
end

tests["a marker outside a comment is not reported"] = function()
  for _, line in ipairs({
    "local TODO_LIST = 1", "-- TODO_LIST is long", "// TODOs", "# a todo", 'log("// TODO: x")', 'log("  # TODO: x", 1)',
    "TODO: x", "fun x() = TODO()", "run(); TODO()", "case TODO:", "http://example.com/TODO", "[list](#TODO)", "**/TODO",
    "# see TODO.md", "// shows `TODO`", "/* one */ TODO()", "a = b * TODO", "size-- + TODO",
  }) do
    helpers.equal(nil, find(line))
  end
end

tests["prose has markers only in block comments"] = function()
  for _, filetype in ipairs({ "markdown", "text", "rst" }) do
    helpers.equal(nil, find("# TODO", filetype))
    helpers.equal(nil, find("* TODO: buy milk", filetype))
    helpers.equal({ "TODO", 12, "say more" }, find("don't <!-- TODO: say more -->", filetype))
  end
end

tests["the list is ordered by kind, path and line"] = function()
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/.gitignore", { "build" })
  helpers.write(dir .. "/.config/hidden.toml", { "# TODO: hidden" })
  helpers.write(dir .. "/.git/info/notes.lua", { "-- TODO: inside git" })
  helpers.write(dir .. "/build/out.lua", { "-- TODO: ignored" })
  helpers.write(dir .. "/a.lua", { "return 1 -- TODO: a", "-- REVIEW: a", "-- FIXME: a", 'return "TODO"' })
  helpers.write(dir .. "/b:1 c.lua", vim.list_extend({ "-- REVIEW: b2" }, vim.fn["repeat"]({ "-- REVIEW: b" }, 10)))
  helpers.write(dir .. "/README.md", { "# TODO", "<!-- FIXME: readme -->" })
  local expected = { "REVIEW a.lua:2:4 a", "REVIEW b:1 c.lua:1:4 b2" }
  for line = 2, 11 do
    expected[#expected + 1] = ("REVIEW b:1 c.lua:%d:4 b"):format(line)
  end
  vim.list_extend(expected, {
    "FIXME README.md:2:6 readme", "FIXME a.lua:3:4 a", "TODO .config/hidden.toml:1:3 hidden", "TODO a.lua:1:13 a",
  })
  helpers.equal(expected, searched(dir))
end

tests["a row names the kind and the place in the grep format"] = function()
  with_picker(function()
    local row = todo.row_format()({ kind = "TODO", path = "src/a.lua", line = 3, column = 7, text = "one\ttwo|three" })
    helpers.equal("TODO  |src/a.lua:3:7: one two three", row)
  end)
end

tests["the picker opens first and gets its rows later"] = function()
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/a.lua", { "-- TODO: a", "-- REVIEW: b" })
  with_picker(function(picker)
    open_in(dir)
    helpers.equal({}, picker.written)
    assert(picker.opts._resume_reload())
    picker.wait_for_end()
    helpers.equal({ { "REVIEW|a.lua:2:4: b", "TODO  |a.lua:1:4: a" } }, picker.written)
    assert(not picker.opts._resume_reload())
    helpers.equal(0, picker.hidden)
  end)
end

local function kept_after(keys)
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/a.lua", { "-- TODO: a", "-- REVIEW: see 1:2: b", "return 1 -- FIXME" })
  helpers.write(dir .. "/b.lua", { "-- FIXME(ann): c" })
  local window = fzf_window.open(dir, vim.fn.tempname(), "require('ui.todo').open()")
  fzf_window.wait_for(window, { "4/4" })
  window:type(keys)
  local function items()
    return window:run([[
      return vim.tbl_map(function(item)
        return ("%s:%d:%d %s"):format(vim.fs.basename(vim.fn.bufname(item.bufnr)), item.lnum, item.col, item.text)
      end, vim.fn.getqflist())
    ]])
  end
  vim.wait(20000, function()
    return items()[1] ~= nil
  end, 20)
  local kept = items()
  fzf_window.quit(window)
  return kept
end

tests["the kept list names the kind of every comment"] = function()
  helpers.equal({
    "a.lua:1:4 TODO a", "a.lua:2:4 REVIEW see 1:2: b", "a.lua:3:13 FIXME", "b.lua:1:4 FIXME (ann): c",
  }, kept_after("<C-q>"))
  helpers.equal({ "a.lua:2:4 REVIEW see 1:2: b", "a.lua:3:13 FIXME" }, kept_after("<Tab><Tab><CR>"))
end

tests["closing the picker during the search leaves the list to be loaded again"] = function()
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/a.lua", { "-- TODO: a" })
  with_picker(function(picker)
    open_in(dir)
    picker.opts.winopts.on_close()
    picker.wait_for_end()
    helpers.equal({}, picker.written)
    assert(picker.opts._resume_reload())
    picker.start()
    picker.wait_for_end()
    helpers.equal({ { "TODO  |a.lua:1:4: a" } }, picker.written)
  end)
end

tests["an empty list closes itself with a message and drops the keys typed for it"] = function()
  local dir = helpers.empty_repo()
  with_picker(function(picker)
    open_in(dir)
    picker.wait_for_end()
    helpers.equal(1, picker.hidden)
    vim.wait(100)
    helpers.equal({ "No REVIEW, FIXME or TODO comments in " .. vim.fn.fnamemodify(dir, ":~") }, picker.messages)
    vim.cmd.enew()
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "text" })
    helpers.press("x")
    helpers.equal({ "text" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
    vim.wait(800)
    helpers.press("x")
    helpers.equal({ "ext" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)
end

tests["a project without markers has no rows and no problem"] = function()
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/a.lua", { "return TODO" })
  helpers.write(dir .. "/secret.lua", { "-- TODO: unreadable" })
  vim.uv.fs_chmod(dir .. "/secret.lua", 0)
  local rows, problem = searched(dir)
  helpers.equal({}, rows)
  helpers.equal(nil, problem)
end

tests["a search in a missing folder reports a problem"] = function()
  local rows, problem = searched(vim.fn.tempname() .. "/missing")
  helpers.equal({}, rows)
  assert(vim.startswith(problem, "The search for comments failed: ENOENT"), problem)
end

tests["a stopped search gives no answer"] = function()
  local dir, answered = helpers.empty_repo(), false
  helpers.write(dir .. "/a.lua", { "-- TODO: a" })
  local stop = search.start(dir, plain_row, function()
    answered = true
  end)
  stop()
  vim.wait(300)
  assert(not answered)
end

tests["a long list is built in slices"] = function()
  local dir, slices, rows = helpers.empty_repo(), 0, nil
  helpers.write(dir .. "/a.lua", vim.fn["repeat"]({ "-- TODO: a" }, 30000))
  search.start(dir, plain_row, function(found)
    rows = found
  end)
  local defer = vim.defer_fn
  vim.defer_fn = function(...)
    slices = slices + 1
    return defer(...)
  end
  vim.wait(20000, function()
    return rows ~= nil
  end, 5)
  vim.defer_fn = defer
  helpers.equal(30000, #rows)
  helpers.equal("TODO a.lua:30000:4 a", rows[30000])
  assert(slices > 2, "the list was built in one go")
end

tests["markers are colored in files, but not in big ones or in other buffers"] = function()
  highlight.setup()
  vim.cmd.enew()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "x = 1 -- FIXME: y", 'say("TODO")' })
  local function colored()
    vim.cmd("redraw!")
    return vim.tbl_filter(function(column)
      return vim.fn.screenattr(1, column) ~= vim.fn.screenattr(1, 1)
    end, vim.fn.range(1, 20))
  end
  vim.api.nvim_set_hl(0, "CommentFixme", { bold = true })
  helpers.equal({ 10, 11, 12, 13, 14 }, colored())
  vim.bo.filetype = "bigfile"
  helpers.equal({}, colored())
  vim.bo.filetype = ""
  vim.bo.buftype = "nofile"
  helpers.equal({}, colored())
  vim.bo.buftype = ""
end

tests["each kind has its own readable color in both themes"] = function()
  for _, theme in ipairs({ "plain_light", "plain_dark" }) do
    vim.cmd.colorscheme(theme)
    local backgrounds = {
      vim.api.nvim_get_hl(0, { name = "Normal" }).bg, vim.api.nvim_get_hl(0, { name = "FzfLuaFzfCursorLine" }).bg,
    }
    local seen = {}
    for _, kind in ipairs(marker.kinds) do
      local color = vim.api.nvim_get_hl(0, { name = marker.group(kind) }).fg
      assert(not seen[color], theme .. " repeats the color of " .. kind)
      seen[color] = true
      for _, background in ipairs(backgrounds) do
        local ratio = helpers.contrast(color, background)
        assert(ratio >= 4.5, ("%s in %s has contrast %.2f"):format(kind, theme, ratio))
      end
    end
  end
end

return tests
