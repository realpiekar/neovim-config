local signs = require("diff.signs")
local process = require("git.changes.process")
local editor = require("editor")
local helpers = require("helpers")
local tests = {}

local names = {
  ["┃ ChangeAdd"] = "add", ["┃ ChangeModify"] = "change", ["▁ ChangeDelete"] = "delete",
  ["▔ ChangeDelete"] = "topdelete", ["~ ChangeModify"] = "changedelete",
  ["┃ ChangeStagedAdd"] = "staged add", ["┃ ChangeStagedModify"] = "staged change",
  ["▁ ChangeStagedDelete"] = "staged delete", ["▔ ChangeStagedDelete"] = "staged topdelete",
  ["~ ChangeStagedModify"] = "staged changedelete",
}

local function write_bytes(path, bytes)
  local file = assert(io.open(path, "wb"))
  file:write(bytes)
  file:close()
end

local function read_bytes(path)
  local file = assert(io.open(path, "rb"))
  local bytes = file:read("*a")
  file:close()
  return bytes
end

local function wait_for(read, expected)
  local actual
  vim.wait(60000, function()
    actual = read()
    return vim.deep_equal(expected, actual)
  end, 20)
  helpers.equal(expected, actual)
end

local function shown_signs()
  local namespace = vim.api.nvim_get_namespaces().change_signs
  local shown = {}
  for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(0, namespace, 0, -1, { details = true })) do
    local details = mark[4]
    for row = mark[2], details.invalid and -1 or details.end_row do
      shown[row + 1] = names[vim.trim(details.sign_text) .. " " .. details.sign_hl_group]
    end
  end
  return shown
end

local function expect_signs(expected)
  wait_for(shown_signs, expected)
end

local function expect_staged(file, expected)
  local folder = vim.fn.tempname()
  wait_for(function()
    helpers.git(file.dir, "checkout-index", "--force", "--prefix=" .. folder .. "/", "--", file.name)
    return read_bytes(folder .. "/" .. file.name)
  end, expected)
end

local function edit(file, options)
  signs.setup()
  vim.cmd(("edit! %s %s"):format(options or "", vim.fn.fnameescape(file.dir .. "/" .. file.name)))
end

local function open(committed, changed, options)
  local file = { dir = helpers.empty_repo(), name = "file.txt" }
  write_bytes(file.dir .. "/file.txt", committed)
  helpers.commit(file.dir, "Add the file")
  write_bytes(file.dir .. "/file.txt", changed)
  edit(file, options)
  return file
end

local function act(name, lnum)
  vim.api.nvim_win_set_cursor(0, { lnum, 0 })
  signs[name]()
end

local function saved_bytes(file)
  vim.cmd("silent write")
  return read_bytes(file.dir .. "/" .. file.name)
end

local function stage_after_hashing(object)
  local git = process.git
  process.git = function(root, args, opts)
    local out = git(root, args, opts)
    if args[1] == "hash-object" then
      process.git = git
      git(root, { "update-index", "--cacheinfo", "100644," .. object .. ",file.txt" })
    end
    return out
  end
end

tests["each kind of change gets its sign"] = function()
  open("one\ntwo\nthree\nfour\nfive\nsix\nseven\neight\n", "two\nthree 3\nfour\nnew\nfive\nseven\n")
  expect_signs({ [1] = "topdelete", [2] = "change", [4] = "add", [5] = "delete", [6] = "delete" })
end

tests["staging takes only the change under the cursor"] = function()
  local file = open("one\ntwo\nthree\nfour\n", "one 1\ntwo\nthree\nfour 4\n")
  expect_signs({ [1] = "change", [4] = "change" })
  act("stage", 4)
  expect_signs({ [1] = "change", [4] = "staged change" })
  expect_staged(file, "one\ntwo\nthree\nfour 4\n")
  helpers.equal("one 1\ntwo\nthree\nfour 4\n", read_bytes(file.dir .. "/file.txt"))
end

tests["staging a staged change takes it back"] = function()
  local file = open("one\ntwo\nthree\nfour\n", "one 1\ntwo\nthree\nfour 4\n")
  expect_signs({ [1] = "change", [4] = "change" })
  act("stage", 1)
  expect_signs({ [1] = "staged change", [4] = "change" })
  act("stage", 1)
  expect_signs({ [1] = "change", [4] = "change" })
  expect_staged(file, "one\ntwo\nthree\nfour\n")
end

tests["staging keeps a change that someone else staged at the same time"] = function()
  local file = open("one\ntwo\nthree\nfour\n", "one 1\ntwo\nthree\nfour 4\n")
  expect_signs({ [1] = "change", [4] = "change" })
  helpers.write(file.dir .. "/other.txt", { "one 1", "two", "three", "four" })
  local other = helpers.git(file.dir, "hash-object", "-w", "other.txt")
  stage_after_hashing(other)
  editor.with_messages(function(messages)
    act("stage", 4)
    wait_for(function()
      return messages
    end, { "The index has changed, try again" })
  end)
  expect_signs({ [1] = "staged change", [4] = "change" })
  expect_staged(file, "one 1\ntwo\nthree\nfour\n")
  act("stage", 4)
  expect_signs({ [1] = "staged change", [4] = "staged change" })
  expect_staged(file, "one 1\ntwo\nthree\nfour 4\n")
end

tests["the dot command stages the next change"] = function()
  local file = open("one\ntwo\nthree\nfour\n", "one 1\ntwo\nthree\nfour 4\n")
  expect_signs({ [1] = "change", [4] = "change" })
  act("stage", 1)
  expect_signs({ [1] = "staged change", [4] = "change" })
  vim.api.nvim_win_set_cursor(0, { 4, 0 })
  vim.cmd("normal! .")
  expect_signs({ [1] = "staged change", [4] = "staged change" })
  expect_staged(file, "one 1\ntwo\nthree\nfour 4\n")
end

tests["removed first and last lines can be staged"] = function()
  local file = open("one\ntwo\nthree\nfour\n", "two\nthree\n")
  expect_signs({ [1] = "topdelete", [2] = "delete" })
  act("stage", 1)
  expect_signs({ [1] = "staged topdelete", [2] = "delete" })
  expect_staged(file, "two\nthree\nfour\n")
  act("stage", 2)
  expect_signs({ [1] = "staged topdelete", [2] = "staged delete" })
  expect_staged(file, "two\nthree\n")
end

tests["removed first and last lines can be put back"] = function()
  local file = open("one\ntwo\nthree\nfour\n", "two\nthree\n")
  expect_signs({ [1] = "topdelete", [2] = "delete" })
  act("reset", 2)
  expect_signs({ [1] = "topdelete" })
  act("reset", 1)
  expect_signs({})
  helpers.equal("one\ntwo\nthree\nfour\n", saved_bytes(file))
end

tests["a missing end of line is staged and put back"] = function()
  local file = open("one\ntwo\n", "one\ntwo")
  expect_signs({ [2] = "change" })
  act("stage", 2)
  expect_signs({ [2] = "staged change" })
  expect_staged(file, "one\ntwo")
  file = open("one\ntwo", "one\ntwo\nthree\n")
  expect_signs({ [3] = "add" })
  act("reset", 3)
  expect_signs({})
  helpers.equal("one\ntwo", saved_bytes(file))
end

tests["an earlier change leaves the missing end of line alone"] = function()
  local file = open("one\ntwo\nthree", "one 1\ntwo\nthree\n")
  expect_signs({ [1] = "change", [3] = "change" })
  act("stage", 1)
  expect_signs({ [1] = "staged change", [3] = "change" })
  expect_staged(file, "one 1\ntwo\nthree")
end

tests["DOS line ends are kept"] = function()
  local file = open("one\r\ntwo\r\nthree\r\n", "one 1\r\ntwo\r\nthree 3\r\n")
  expect_signs({ [1] = "change", [3] = "change" })
  helpers.equal("dos", vim.bo.fileformat)
  act("stage", 1)
  expect_signs({ [1] = "staged change", [3] = "change" })
  expect_staged(file, "one 1\r\ntwo\r\nthree\r\n")
  act("reset", 3)
  expect_signs({ [1] = "staged change" })
  helpers.equal("one 1\r\ntwo\r\nthree\r\n", saved_bytes(file))
end

tests["Mac line ends that replaced Unix ones are put back"] = function()
  local file = open("one\ntwo\n", "one\rTWO\r", "++ff=mac")
  expect_signs({ [1] = "change", [2] = "add" })
  act("reset", 1)
  helpers.equal("one\ntwo\n", saved_bytes(file))
end

tests["nothing is put back after a change from Mac line ends until the file is saved"] = function()
  local file = open("one\ntwo\n", "one\rTWO\r", "++ff=mac")
  expect_signs({ [1] = "change", [2] = "add" })
  vim.bo.fileformat = "unix"
  editor.with_messages(function(messages)
    act("reset", 1)
    helpers.equal({ "Save the file first, its line ends have changed" }, messages)
  end)
  helpers.equal("one\nTWO\n", saved_bytes(file))
  expect_signs({ [2] = "change" })
  act("reset", 2)
  helpers.equal("one\ntwo\n", saved_bytes(file))
end

tests["DOS line ends stay out of an index without them"] = function()
  local file = open("one\ntwo\nthree\n", "one 1\r\ntwo\r\nthree 3\r\n")
  expect_signs({ [1] = "change", [3] = "change" })
  act("stage", 1)
  expect_signs({ [1] = "staged change", [3] = "change" })
  expect_staged(file, "one 1\ntwo\nthree\n")
end

tests["mixed line ends are staged as they are"] = function()
  local file = open("one\r\ntwo\nthree\r\nfour\r\n", "one 1\r\ntwo\r\nthree\r\nfour 4\r\n")
  expect_signs({ [1] = "change", [2] = "change", [4] = "change" })
  helpers.equal("dos", vim.bo.fileformat)
  act("stage", 4)
  expect_signs({ [1] = "change", [2] = "change", [4] = "staged change" })
  expect_staged(file, "one\r\ntwo\nthree\r\nfour 4\r\n")
  act("reset", 1)
  helpers.equal({ "one", "two", "three", "four 4" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
end

tests["another encoding is kept"] = function()
  local committed = "za\191\243\179\230\ng\234\156l\185\nja\159\241\n"
  local changed = "za\191\243\179\n\234g\234\156l\185\nja\159\n"
  local file = open(committed, changed, "++enc=cp1250")
  expect_signs({ [1] = "change", [2] = "change", [3] = "change" })
  helpers.equal("zażół", vim.api.nvim_buf_get_lines(0, 0, 1, false)[1])
  act("stage", 2)
  expect_signs({ [1] = "staged change", [2] = "staged change", [3] = "staged change" })
  expect_staged(file, changed)
  file = open("\191\243\179w\nplain\n", "\179\243\191ko\nplain\n", "++enc=cp1250")
  expect_signs({ [1] = "change" })
  act("reset", 1)
  helpers.equal("\191\243\179w\nplain\n", saved_bytes(file))
end

tests["UTF-16 with a byte order mark is kept"] = function()
  local function encode(text)
    return "\255\254" .. vim.iconv(text, "utf-8", "utf-16le")
  end
  local file = open(encode("żółw\ndwa\ntrzy\n"), encode("żółwie\ndwa\ntrzy 3\n"))
  expect_signs({ [1] = "change", [3] = "change" })
  act("stage", 1)
  expect_signs({ [1] = "staged change", [3] = "change" })
  expect_staged(file, encode("żółwie\ndwa\ntrzy\n"))
  act("reset", 3)
  expect_signs({ [1] = "staged change" })
  helpers.equal(encode("żółwie\ndwa\ntrzy\n"), saved_bytes(file))
end

tests["an added byte order mark is staged and put back"] = function()
  local file = open("one\ntwo\n", "\239\187\191one\ntwo\n")
  expect_signs({ [1] = "change" })
  act("reset", 1)
  helpers.equal("one\ntwo\n", saved_bytes(file))
  file = open("one\ntwo\n", "\239\187\191one\ntwo\n")
  expect_signs({ [1] = "change" })
  act("stage", 1)
  expect_staged(file, "\239\187\191one\ntwo\n")
  expect_signs({})
end

tests["a new file has signs once Git knows it"] = function()
  local file = { dir = helpers.empty_repo(), name = "new.txt" }
  write_bytes(file.dir .. "/new.txt", "one\ntwo\n")
  edit(file)
  editor.with_messages(function(messages)
    signs.stage()
    signs.reset()
    helpers.equal({ "No hunk to stage", "No hunk to reset" }, messages)
  end)
  helpers.git(file.dir, "add", "--intent-to-add", "new.txt")
  signs.changed(file.dir)
  expect_signs({ [1] = "add", [2] = "add" })
  act("stage", 2)
  expect_signs({ [1] = "staged add", [2] = "staged add" })
  expect_staged(file, "one\ntwo\n")
end

tests["a commit made outside clears the signs"] = function()
  local file = open("one\ntwo\n", "one\ntwo 2\n")
  expect_signs({ [2] = "change" })
  helpers.commit(file.dir, "Change the second line")
  expect_signs({})
end

tests["a file moved in Git keeps its buffer"] = function()
  local file = open("one\ntwo\nthree\nfour\n", "one\ntwo 2\nthree\nfour\n")
  expect_signs({ [2] = "change" })
  helpers.git(file.dir, "mv", "file.txt", "moved.txt")
  wait_for(function()
    return vim.fs.basename(vim.api.nvim_buf_get_name(0))
  end, "moved.txt")
  expect_signs({ [2] = "change" })
end

tests["typing updates the signs"] = function()
  open("one\ntwo\nthree\n", "one\ntwo\nthree\n")
  wait_for(function()
    return vim.b.git_status ~= nil
  end, true)
  vim.api.nvim_buf_set_lines(0, 1, 2, false, { "two 2", "more" })
  expect_signs({ [2] = "change", [3] = "add" })
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  helpers.equal(true, signs.at_cursor())
  signs.reset()
  helpers.equal({ "one", "two", "three" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  wait_for(signs.at_cursor, false)
  expect_signs({})
end

tests["a file that has become big loses its signs until it is small again"] = function()
  open("one\ntwo\n", "one\nthree\n")
  expect_signs({ [2] = "change" })
  vim.cmd("noautocmd setlocal filetype=bigfile")
  vim.api.nvim_exec_autocmds("BufReadPost", { group = "change_signs", buffer = 0 })
  expect_signs({})
  helpers.equal(nil, vim.b.git_status)
  vim.cmd("noautocmd setlocal filetype=text")
  vim.api.nvim_exec_autocmds("BufReadPost", { group = "change_signs", buffer = 0 })
  expect_signs({ [2] = "change" })
end

tests["signs follow a change of the type to a big file and back"] = function()
  open("one\ntwo\n", "one\nthree\n")
  expect_signs({ [2] = "change" })
  vim.bo.filetype = "bigfile"
  expect_signs({})
  vim.bo.filetype = "text"
  expect_signs({ [2] = "change" })
end

return tests
