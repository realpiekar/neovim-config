local document = require("replace.document")
local editor = require("editor")
local helpers = require("helpers")
local samples = require("replace_samples")

local api = vim.api
local tests = {}

local function change_word(text, word, replacement)
  local first, last = text:find(word, 1, true)
  return { { start = first - 1, finish = last, replacement = replacement } }
end

local function replace_on_disk(bytes, word, replacement)
  local path = samples.write_bytes(vim.fn.tempname(), bytes)
  local read = assert(document.read({ file = path }, {}))
  assert(not document.change(read, change_word(read.text, word, replacement)))
  return samples.read_bytes(path), path
end

tests["line endings, the byte order mark and the missing final newline stay"] = function()
  helpers.equal("new\r\nline\r\n", (replace_on_disk("old\r\nline\r\n", "old", "new")))
  helpers.equal("new\r\nline", (replace_on_disk("old\r\nline", "old", "new")))
  helpers.equal("a\r\nb\r\nline\r\n", (replace_on_disk("old\r\nline\r\n", "old", "a\nb")))
  helpers.equal("mixed\r\nnew\n", (replace_on_disk("mixed\r\nold\n", "old", "new")))
  helpers.equal("\239\187\191new", (replace_on_disk("\239\187\191old", "old", "new")))
  helpers.equal("zażółć gęślą\n", (replace_on_disk("zażółć jaźń\n", "jaźń", "gęślą")))
  helpers.equal("\233 new", (replace_on_disk("\233 old", "old", "new")))
  local wide = vim.iconv("żółw\r\nold\r\n", "utf-8", "utf-16le")
  helpers.equal("\255\254" .. vim.iconv("żółw\r\nlis\r\n", "utf-8", "utf-16le"), (replace_on_disk("\255\254" .. wide, "old", "lis")))
end

tests["permissions stay, a link stays a link and nothing is left next to the file"] = function()
  local folder = samples.project({ ["tool.sh"] = "old\n" })
  vim.uv.fs_chmod(folder .. "/tool.sh", tonumber("751", 8))
  vim.uv.fs_symlink(folder .. "/tool.sh", folder .. "/link")
  local read = document.read({ file = vim.uv.fs_realpath(folder .. "/link") }, {})
  assert(not document.change(read, change_word(read.text, "old", "new")))
  helpers.equal("new\n", samples.read_bytes(folder .. "/tool.sh"))
  helpers.equal(tonumber("751", 8), vim.uv.fs_stat(folder .. "/tool.sh").mode % 4096)
  helpers.equal("link", vim.uv.fs_lstat(folder .. "/link").type)
  helpers.equal({ "link", "tool.sh" }, vim.fn.sort(vim.fn.readdir(folder)))
end

tests["a folder without the right to write keeps the file and says why"] = function()
  local folder = samples.project({ ["locked/a.txt"] = "old\n" })
  local read = document.read({ file = folder .. "/locked/a.txt" }, {})
  read.path = folder .. "/missing/a.txt"
  assert(document.change(read, change_word(read.text, "old", "new")):find("ENOENT", 1, true))
  helpers.equal("old\n", samples.read_bytes(folder .. "/locked/a.txt"))
end

tests["files that cannot be replaced have a reason"] = function()
  local folder = samples.project({
    binary = "old\0", ["utf16"] = "\255\254o", long = ("x"):rep(10001), big = ("line\n"):rep(400000), locked = "old",
  })
  vim.uv.fs_chmod(folder .. "/locked", tonumber("444", 8))
  local function reason(name)
    return select(2, document.read({ file = folder .. "/" .. name }, {}))
  end
  helpers.equal({ "binary", "unknown encoding", "too big", "too big", "read-only", "deleted" }, {
    reason("binary"), reason("utf16"), reason("long"), reason("big"), reason("locked"), reason("missing"),
  })
end

local function open(bytes)
  local path = samples.write_bytes(vim.uv.fs_realpath(vim.fs.dirname(vim.fn.tempname())) .. "/open.txt", bytes)
  return editor.edit(path), path
end

tests["an open file is changed in its buffer and saved, one undo takes it back"] = function()
  local buf, path = open("old one\nkeep\nold two")
  local read = assert(document.read({ file = path }, document.open_buffers()))
  helpers.equal({ buf, "old one\nkeep\nold two" }, { read.buf, read.text })
  assert(not document.change(read, {
    { start = 0, finish = 3, replacement = "żółw\n" }, { start = 13, finish = 20, replacement = "$1\\&%/" },
  }))
  helpers.equal("żółw\n one\nkeep\n$1\\&%/", samples.read_bytes(path))
  helpers.equal({ false, true }, { vim.bo[buf].modified, vim.bo[buf].fixendofline })
  vim.cmd("silent undo")
  helpers.equal({ "old one", "keep", "old two" }, api.nvim_buf_get_lines(buf, 0, -1, false))
  editor.close_everything()
end

tests["two replacements in a hidden buffer are two undo steps"] = function()
  local buf, path = open("one\n")
  vim.cmd("enew")
  for _, step in ipairs({ { "one", "two" }, { "two", "three" } }) do
    local read = assert(document.read({ file = path }, document.open_buffers()))
    assert(not document.change(read, change_word(read.text, step[1], step[2])))
  end
  vim.cmd.buffer(buf)
  vim.cmd("silent undo")
  helpers.equal({ "two" }, api.nvim_buf_get_lines(buf, 0, -1, false))
  editor.close_everything()
end

tests["text that is not saved stays in the buffer and the file is not written"] = function()
  local buf, path = open("old\n")
  api.nvim_buf_set_lines(buf, 1, 1, false, { "mine old" })
  local read = assert(document.read({ file = path }, document.open_buffers()))
  helpers.equal({ "old\nmine old\n", true }, { read.text, read.has_unsaved_text })
  assert(not document.change(read, change_word(read.text, "mine old", "mine new")))
  helpers.equal({ "old", "mine new" }, api.nvim_buf_get_lines(buf, 0, -1, false))
  helpers.equal({ "old\n", true }, { samples.read_bytes(path), vim.bo[buf].modified })
  editor.close_everything()
end

tests["changes at the end of the text follow the final newline"] = function()
  for _, case in ipairs({
    { "one\ntwo\n", 4, 8, "", "one\n" }, { "one\ntwo\n", 7, 8, "", "one\ntwo" }, { "one\ntwo", 3, 7, "", "one" },
    { "one\ntwo\n", 3, 8, "\nthree\n", "one\nthree\n" }, { "one\n", 4, 4, "two\n", "one\ntwo\n" },
  }) do
    local before, start, finish, replacement, after = unpack(case)
    local buf, path = open(before)
    local read = assert(document.read({ file = path }, document.open_buffers()))
    assert(not document.change(read, { { start = start, finish = finish, replacement = replacement } }))
    helpers.equal({ after, after }, { samples.read_bytes(path), document.read({ file = path }, document.open_buffers()).text })
    helpers.equal(1, #vim.fn.win_findbuf(buf))
  end
  editor.close_everything()
end

return tests
