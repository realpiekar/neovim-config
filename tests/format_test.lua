local helpers = require("helpers")
local with_values = require("replacing").with_values
local tests = {}

require("config.format").setup()

local function markdown_file(lines, script)
  local dir = helpers.empty_repo()
  local prettier = dir .. "/node_modules/.bin/prettier"
  helpers.write(prettier, { "#!/bin/sh", script })
  vim.fn.setfperm(prettier, "rwxr-xr-x")
  helpers.write(dir .. "/docs/notes.md", lines)
  vim.cmd.edit(dir .. "/docs/notes.md")
  vim.bo.filetype = "markdown"
  return dir
end

local function buffer_lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

local function notices_during(action, finished)
  local notices = {}
  local function keep(message, level)
    table.insert(notices, { message, level })
  end
  with_values(vim, { notify = keep }, function()
    action()
    assert(vim.wait(20000, function()
      return #notices > 0 or finished and finished()
    end, 5), "formatting did not finish")
  end)
  return notices
end

local function format_with(mode)
  local tick = vim.b.changedtick
  return notices_during(function()
    helpers.run_shortcut(mode, "<leader>cf")
  end, function()
    return vim.b.changedtick ~= tick
  end)
end

tests["formatting changes only what prettier changed and is undone at once"] = function()
  markdown_file({ "# Title", "", "* one", "* two", "", "last", "", "", "end" }, "sed 's/^[*] /- /' | cat -s")
  vim.api.nvim_buf_set_lines(0, 5, 6, false, { "last line" })
  vim.cmd("let &undolevels = &undolevels")
  local ns = vim.api.nvim_create_namespace("format_test")
  local mark = vim.api.nvim_buf_set_extmark(0, ns, 5, 5, {})
  vim.api.nvim_buf_set_mark(0, "a", 3, 2, {})
  vim.api.nvim_win_set_cursor(0, { 9, 2 })
  helpers.equal({}, format_with("n"))
  helpers.equal({ "# Title", "", "- one", "- two", "", "last line", "", "end" }, buffer_lines())
  helpers.equal({ 8, 2 }, vim.api.nvim_win_get_cursor(0))
  helpers.equal({ 3, 2 }, vim.api.nvim_buf_get_mark(0, "a"))
  helpers.equal({ 5, 5 }, vim.api.nvim_buf_get_extmark_by_id(0, ns, mark, {}))
  vim.cmd("silent undo")
  helpers.equal({ "# Title", "", "* one", "* two", "", "last line", "", "", "end" }, buffer_lines())
end

tests["formatting a selection leaves the other lines alone"] = function()
  local lines = { "one  word", "", "two  words", "", "three  words" }
  markdown_file(lines, "sed 's/  / /'")
  vim.cmd("normal! 3GV")
  helpers.equal({}, format_with("x"))
  vim.cmd("normal! \27")
  helpers.equal({ "one  word", "", "two words", "", "three  words" }, buffer_lines())
  helpers.equal({}, notices_during(function()
    vim.cmd("4,5Format")
  end, function()
    return buffer_lines()[5] == "three words"
  end))
  helpers.equal({ "one  word", "", "two words", "", "three words" }, buffer_lines())
end

local function format_lines(before, formatted, first, last)
  local dir = markdown_file(before, "cat > /dev/null; cat docs/formatted")
  helpers.write(dir .. "/.prettierrc", { "{}" })
  helpers.write(dir .. "/docs/formatted", formatted)
  local tick = vim.b.changedtick
  helpers.equal({}, notices_during(function()
    vim.cmd(("%d,%dFormat"):format(first, last))
  end, function()
    return vim.b.changedtick ~= tick
  end))
  return buffer_lines()
end

local table_before = { "|a|b|", "|-|-|", "|1|2|" }
local table_after = { "| a   | b   |", "| --- | --- |", "| 1   | 2   |" }

local function join(...)
  return vim.iter({ ... }):flatten():totable()
end

tests["formatting a table does not repeat the list right under a heading"] = function()
  local list, formatted_list = { "# Title", "* one", "* two", "" }, { "# Title", "", "- one", "- two", "" }
  local before, formatted = join(list, table_before), join(formatted_list, table_after)
  helpers.equal(join(list, table_after), format_lines(before, formatted, 5, 7))
  helpers.equal(join(formatted_list, table_before), format_lines(before, formatted, 2, 3))
  helpers.equal(formatted, format_lines(before, formatted, 1, 7))
end

tests["a list formatted in part keeps the marker of its neighbours"] = function()
  local function check(before, formatted, first, last, expected)
    helpers.equal(expected, format_lines(before, formatted, first, last))
  end
  check({ "* loose", "", "* some   items", "", "* here" }, { "- loose", "", "- some items", "", "- here" }, 3, 3,
    { "* loose", "", "* some items", "", "* here" })
  check({ "* loose", "", "* some   items", "", "* here" }, { "- loose", "", "- some items", "", "- here" }, 1, 5,
    { "- loose", "", "- some items", "", "- here" })
  check({ "1) one", "", "2) two   words", "", "3) three" }, { "1. one", "", "2. two words", "", "3. three" }, 3, 3,
    { "1) one", "", "2) two words", "", "3) three" })
  check({ "* one   word", "", "  + inner", "", "* two" }, { "- one word", "", "  - inner", "", "- two" }, 1, 3,
    { "* one word", "", "  - inner", "", "* two" })
  check({ "> + quoted   text", ">", "> + two" }, { "> - quoted text", ">", "> - two" }, 1, 1,
    { "> + quoted text", ">", "> + two" })
  check({ "* one   word", "", "- two" }, { "- one word", "", "* two" }, 1, 1, { "* one word", "", "- two" })
  check({ "+ one", "+ two", "", "text", "", "* three" }, { "- one", "- two", "", "text", "", "- three" }, 1, 1,
    { "- one", "- two", "", "text", "", "* three" })
end

tests["formatting a table does not repeat the wrapped text above it"] = function()
  local before = join("# Title", "one two three", "", table_before, "", "one two", "", "three four")
  local formatted = join("# Title", "", "one two", "three", "", table_after, "", "one", "two", "", "three", "four")
  helpers.equal(join("# Title", "one two three", "", table_after, "", "one two", "", "three four"),
    format_lines(before, formatted, 4, 6))
  helpers.equal(join("# Title", "one two three", "", table_before, "", "one", "two", "", "three four"),
    format_lines(before, formatted, 8, 8))
end

tests["a formatted file stays unmodified"] = function()
  local dir = markdown_file({ "- one" }, "cat; touch finished")
  helpers.write(dir .. "/.prettierrc", { "{}" })
  local tick = vim.b.changedtick
  helpers.equal({}, notices_during(function()
    vim.cmd("Format")
  end, function()
    return vim.uv.fs_stat(dir .. "/finished") ~= nil
  end))
  vim.wait(50)
  helpers.equal({ tick, false }, { vim.b.changedtick, vim.bo.modified })
end

tests["prettier runs where its config is"] = function()
  local dir = markdown_file({ "text" }, "pwd -P; printf '%s\\n' \"$@\"")
  helpers.write(dir .. "/package.json", { '{ "prettier": { "proseWrap": "always" } }' })
  helpers.write(dir .. "/docs/package.json", { '{ "name": "docs" }' })
  helpers.equal({}, format_with("n"))
  helpers.equal({ dir, "--stdin-filepath", dir .. "/docs/notes.md" }, buffer_lines())
end

tests["the result is dropped when the buffer has changed or is gone"] = function()
  markdown_file({ "* one" }, "sed 's/^[*] /- /'")
  local notices = notices_during(function()
    helpers.run_shortcut("n", "<leader>cf")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "* changed" })
  end)
  helpers.equal({ { "Not formatted: the buffer has changed in the meantime", vim.log.levels.WARN } }, notices)
  helpers.equal({ "* changed" }, buffer_lines())
  helpers.equal({}, notices_during(function()
    helpers.run_shortcut("n", "<leader>cf")
    vim.cmd("bwipeout!")
    vim.wait(200)
  end, function()
    return true
  end))
end

tests["formatting again stops the previous run silently"] = function()
  local dir = markdown_file({ "* one" }, "mkdir first 2>/dev/null && exec sleep 60; sed 's/^[*] /- /'")
  helpers.write(dir .. "/.prettierrc", { "{}" })
  helpers.run_shortcut("n", "<leader>cf")
  assert(vim.wait(20000, function()
    return vim.uv.fs_stat(dir .. "/first") ~= nil
  end, 5))
  helpers.equal({}, format_with("n"))
  helpers.equal({ "- one" }, buffer_lines())
end

tests["a failure shows what prettier said and keeps the text"] = function()
  local error_level = vim.log.levels.ERROR
  for script, message in pairs({
    ["echo '[warn] Old option.' >&2; echo '[error] Bad config:' >&2; echo '[error] No end' >&2; exit 2"] =
      "prettier: Bad config: No end",
    ["echo 'code.js:1' >&2; echo 'SyntaxError: Bad token' >&2; exit 1"] = "prettier: SyntaxError: Bad token",
    ["exit 3"] = "prettier: exit code 3",
    ["echo '* half'; kill -9 $$"] = "prettier: stopped by signal 9",
    ["cat >/dev/null"] = "prettier returned no text",
  }) do
    markdown_file({ "* one", "* two" }, script)
    helpers.equal({ { message, error_level } }, format_with("n"))
    helpers.equal({ "* one", "* two" }, buffer_lines())
  end
end

tests["formatting without prettier says so"] = function()
  local dir, path = markdown_file({ "* one" }, "cat"), vim.env.PATH
  vim.fn.delete(dir .. "/node_modules", "rf")
  vim.env.PATH = dir
  local ok, notices = pcall(format_with, "n")
  vim.env.PATH = path
  assert(ok, notices)
  helpers.equal({ { "prettier is not installed", vim.log.levels.ERROR } }, notices)
end

tests["windows line ends survive formatting"] = function()
  local dir = markdown_file({ "* one", "", "* two" }, "sed 's/^[*] /- /' | sed '$!s/$/\r/'")
  vim.bo.fileformat = "dos"
  helpers.equal({}, format_with("n"))
  helpers.equal({ "- one", "", "- two" }, buffer_lines())
  vim.cmd("silent write")
  helpers.equal("- one\r\n\r\n- two\r\n", vim.fn.readblob(dir .. "/docs/notes.md"))
end

tests["a missing final newline is written without an extra empty line"] = function()
  local dir = markdown_file({}, "awk '{ sub(/^[*] /, \"- \"); print }'")
  local file = dir .. "/docs/notes.md"
  for _, case in ipairs({
    { "* one\n* two", "- one\n- two\n", true }, { "- one\n- two", "- one\n- two\n", true },
    { "* one\n* two", "- one\n- two", false },
  }) do
    local before, after, fixed = unpack(case)
    vim.fn.writefile(vim.split(before, "\n"), file, "b")
    vim.cmd("edit!")
    vim.bo.filetype, vim.bo.fixendofline = "markdown", fixed
    helpers.equal({}, format_with("n"))
    helpers.equal({ "- one", "- two" }, buffer_lines())
    vim.cmd("silent update")
    helpers.equal(after, vim.fn.readblob(file))
  end
end

tests["an unnamed markdown buffer is formatted and other files are not"] = function()
  local dir, path = markdown_file({ "* one" }, "echo \"${2##*/}\""), vim.env.PATH
  vim.env.PATH = dir .. "/node_modules/.bin:" .. path
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "* one" })
  vim.bo.filetype = "markdown"
  local ok, notices = pcall(format_with, "n")
  vim.env.PATH = path
  assert(ok, notices)
  helpers.equal({}, notices)
  helpers.equal({ "unnamed.md" }, buffer_lines())
  for filetype, name in pairs({ lua = "lua", [""] = "a file of unknown type" }) do
    vim.bo.filetype = filetype
    helpers.equal({ { "No formatter for " .. name, vim.log.levels.WARN } }, format_with("n"))
  end
  vim.bo.filetype, vim.bo.modifiable = "markdown", false
  helpers.equal({ { "Buffer is not modifiable", vim.log.levels.WARN } }, format_with("n"))
end

return tests
