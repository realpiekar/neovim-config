local signs = require("diff.signs")
local comparison = require("diff.signs.comparison")
local file_text = require("diff.signs.file_text")
local editor = require("editor")
local helpers = require("helpers")
local with_values = require("replacing").with_values
local tests = {}
local old_side, new_side = comparison.old_side, comparison.new_side

local function format(name, encoding, marked)
  return { name = name, encoding = encoding or "utf-8", marked = marked or false }
end

local function parse(bytes, wanted)
  return (file_text.parse_both(bytes, "", wanted))
end

local function text(lines, eol)
  return { lines = lines, eol = eol ~= false }
end

tests["bytes survive reading and writing"] = function()
  local samples = {
    { "", format("unix") },
    { "\n", format("unix") },
    { "one\ntwo", format("unix") },
    { "one\ntwo\n\n", format("unix") },
    { "one\r\ntwo\r\n", format("dos") },
    { "one\r\ntwo", format("dos") },
    { "one\r\ntwo\nthree\r\n", format("dos") },
    { "one\rtwo\r", format("mac") },
    { "\239\187\191one\n", format("unix", "utf-8", true) },
    { "za\191\243\179\230\n", format("unix", "cp1250") },
    { "o\0n\0e\0\n\0", format("unix", "utf-16le") },
    { "\254\255\0o\0n\0e\0\n", format("unix", "utf-16", true) },
  }
  for _, sample in ipairs(samples) do
    helpers.equal(sample[1], file_text.to_bytes(parse(sample[1], sample[2]), sample[2]))
  end
end

tests["line ends are recognised"] = function()
  local whole = parse("one\r\ntwo\r\n", format("dos"))
  helpers.equal({ { "one", "two" }, "\r\n", true, false }, { whole.lines, whole.ending, whole.eol, whole.mixed })
  local mixed = parse("one\r\ntwo\n", format("dos"))
  helpers.equal({ { "one\r", "two" }, "\n", true, true }, { mixed.lines, mixed.ending, mixed.eol, mixed.mixed })
  local plain = parse("one\ntwo", format("dos"))
  helpers.equal({ { "one", "two" }, "\n", false, false }, { plain.lines, plain.ending, plain.eol, plain.mixed })
end

tests["mixed line ends on one side show on both"] = function()
  local one, two = file_text.parse_both("one\r\ntwo\r\n", "one\r\ntwo\n", format("dos"))
  helpers.equal({ "one\r", "two\r" }, one.lines)
  helpers.equal({ "one\r", "two" }, two.lines)
end

tests["line feeds inside Mac lines are kept as carriage returns"] = function()
  local bytes, mac = "one\ntwo\r\nthree\r", format("mac")
  local whole = parse(bytes, mac)
  helpers.equal({ { "one\rtwo", "\rthree" }, "\r", true }, { whole.lines, whole.ending, whole.eol })
  helpers.equal(bytes, file_text.to_bytes(whole, mac))
end

tests["a Mac buffer has the lines of its file"] = function()
  local bytes, path = "one\ntwo\r\nthree\r", vim.fn.tempname()
  vim.fn.writefile(bytes, path)
  vim.cmd("edit! ++ff=mac " .. vim.fn.fnameescape(path))
  local index = parse(bytes, file_text.format_of(0))
  local buffer = file_text.read_buffer(0, index)
  helpers.equal({ index.lines, "\r", true }, { buffer.lines, buffer.ending, buffer.eol })
  helpers.equal(bytes, file_text.to_bytes(buffer, file_text.format_of(0)))
end

tests["Unix lines from the index can be put into a Mac buffer"] = function()
  local mac = format("mac")
  local index, buffer = file_text.parse_both("one\ntwo\n", "one\rtwo\r", mac)
  local groups = comparison.compare(index, buffer).groups
  helpers.equal({ { 1, 1, 1, 2 } }, groups)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, comparison.lines_of(index, groups[1], old_side))
  helpers.equal({ "one\rtwo\r" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
  helpers.equal("one\ntwo\n", file_text.to_bytes(comparison.replace(buffer, index, groups[1], new_side, old_side), mac))
end

tests["blame of text that cannot be converted leaves no popup"] = function()
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/file.txt", { "one" })
  helpers.commit(dir, "Add the file")
  signs.setup()
  vim.cmd("edit! " .. vim.fn.fnameescape(dir .. "/file.txt"))
  assert(vim.wait(60000, function() return vim.b.git_status ~= nil end, 20), "timed out")
  vim.bo.fileencoding = "unknown"
  local loading
  local function start_loading(job)
    loading = job
    return { stop = function() loading = nil end }
  end
  local messages = editor.with_messages(function()
    with_values(vim, { defer_fn = start_loading }, signs.blame)
  end)
  if loading then
    loading()
  end
  helpers.equal({ "Cannot convert utf-8 to unknown" }, messages)
  helpers.equal(1, #vim.api.nvim_list_wins())
end

local function open_versions(versions, attributes, options)
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/.gitattributes", attributes)
  for index, bytes in ipairs(versions) do
    local file = assert(io.open(dir .. "/file.txt", "wb"))
    file:write(bytes)
    file:close()
    helpers.commit(dir, "Version " .. index)
  end
  signs.setup()
  vim.cmd(("edit! %s %s"):format(options, vim.fn.fnameescape(dir .. "/file.txt")))
  editor.wait_for("signs", function() return vim.b.git_status ~= nil end)
end

local function blamed_commits()
  local popup, shown = require("diff.signs.popup"), nil
  local summaries = {}
  for lnum = 1, vim.api.nvim_buf_line_count(0) do
    vim.api.nvim_win_set_cursor(0, { lnum, 0 })
    shown = nil
    local messages = editor.with_messages(function(messages)
      with_values(popup, { open = function(lines) shown = lines[2] and lines[2][1][1] or "-" end }, function()
        signs.blame()
        editor.wait_for("blame", function() return shown or messages[1] end)
      end)
    end)
    summaries[lnum] = shown or messages[1]
  end
  return summaries
end

tests["every Mac line is blamed on its own commit"] = function()
  local versions = { "one\rt\nwo\rthree\r", "one\rt\nwo 2\rthree\r", "one\rt\nwo 2\rthree\rfour" }
  for _, attributes in ipairs({ {}, { "*.txt diff=text" } }) do
    open_versions(versions, attributes, "++ff=mac")
    helpers.equal({ "Version 1", "Version 2", "Version 1", "Version 3" }, blamed_commits())
    vim.api.nvim_buf_set_lines(0, 1, 1, false, { "new" })
    helpers.equal({ "Version 1", "-", "Version 2", "Version 1", "-" }, blamed_commits())
  end
  open_versions(versions, { "*.txt diff" }, "++ff=mac")
  helpers.equal({ "Version 1", "Version 1", "Version 3", "Version 3" }, blamed_commits())
end

tests["lines are blamed on the commit that changed their line ends"] = function()
  open_versions({ "one\ntwo\n" }, {}, "")
  vim.bo.fileformat = "mac"
  helpers.equal({ "-", "-" }, blamed_commits())
  open_versions({ "one\ntwo\n", "one\rtwo\r" }, {}, "++ff=mac")
  helpers.equal({ "Version 2", "Version 2" }, blamed_commits())
  vim.bo.fileformat = "unix"
  helpers.equal({ "-", "-" }, blamed_commits())
end

tests["letters with a line feed byte do not move the blamed line"] = function()
  local function encode(text)
    return vim.iconv(text, "utf-8", "utf-16le")
  end
  open_versions({ encode("Ċ\ntwo\n"), encode("Ċ\ntwo 2\n") }, {}, "++enc=utf-16le")
  helpers.equal({ "Version 1", "Version 2" }, blamed_commits())
end

tests["text that does not fit the encoding is refused"] = function()
  local ok, problem = pcall(file_text.to_bytes, text({ "one" }, false), format("unix", "unknown"))
  helpers.equal({ false, "Cannot convert utf-8 to unknown" }, { ok, problem })
end

tests["line numbers are carried over changes"] = function()
  local groups = { { 1, 2, 0, 0 }, { 5, 1, 3, 2 } }
  local function carry(from, to, lnums)
    return vim.tbl_map(function(lnum)
      return comparison.translator(groups, from, to)(lnum) or "changed"
    end, lnums)
  end
  helpers.equal({ "changed", "changed", 1, 2, "changed", 5 }, carry(old_side, new_side, { 1, 2, 3, 4, 5, 6 }))
  helpers.equal({ 3, 4, "changed", "changed", 6 }, carry(new_side, old_side, { 1, 2, 3, 4, 5 }))
end

tests["replacing one group leaves the others"] = function()
  local old = text({ "one", "two", "three", "four" }, false)
  local new = text({ "two", "2.5", "three", "four 4" })
  local groups = comparison.compare(old, new).groups
  helpers.equal({ { 1, 1, 0, 0 }, { 2, 0, 2, 1 }, { 4, 1, 4, 1 } }, groups)
  local function taken(index)
    local result = comparison.replace(old, new, groups[index], old_side, new_side)
    return { result.lines, result.eol }
  end
  helpers.equal({ { "two", "three", "four" }, false }, taken(1))
  helpers.equal({ { "one", "two", "2.5", "three", "four" }, false }, taken(2))
  helpers.equal({ { "one", "two", "three", "four 4" }, true }, taken(3))
end

tests["a staged change is found below an unstaged one"] = function()
  local state = {
    head = text({ "one", "two", "three" }), index = text({ "one", "two", "three 3" }),
    buffer = text({ "zero", "one", "two", "three 3" }),
  }
  state.unstaged = comparison.compare(state.index, state.buffer)
  state.staged = comparison.compare(state.head, state.index)
  helpers.equal({ 0, 0, 1, 1 }, { unpack(comparison.change_at(state, 1).group, 1, 4) })
  helpers.equal(nil, comparison.change_at(state, 2))
  local change = comparison.change_at(state, 4)
  helpers.equal({ { 3, 1, 3, 1 }, true }, { change.group, change.staged })
end

return tests
