local api = vim.api
local committed_range = require("diff.line_history.committed_range")
local editor = require("editor")
local git_changes = require("git.changes")
local helpers = require("helpers")
local line_history = require("diff.line_history")
local origins = require("diff.origin")
local tests = {}

package.loaded["nvim-web-devicons"] = package.loaded["nvim-web-devicons"] or {
  get_icon = function()
    return "x", "Normal"
  end,
}

local function write_and_commit(dir, name, lines, message)
  helpers.write(dir .. "/" .. name, lines)
  return helpers.commit(dir, message)
end

local function price_repo()
  local dir = helpers.empty_repo()
  local hashes = {
    write_and_commit(dir, "old.lua", { "one", "two", "three", "four", "five" }, "Create"),
    write_and_commit(dir, "old.lua", { "one", "two", "THREE", "four", "five" }, "Shout three"),
    write_and_commit(dir, "old.lua", { "ONE", "two", "THREE", "four", "five" }, "Shout one"),
  }
  helpers.git(dir, "mv", "old.lua", "a new.lua")
  hashes[4] = write_and_commit(dir, "a new.lua", { "ONE", "two", "THREE!", "four", "five" }, "Rename\n\nIt was old.")
  return dir, hashes
end

local function locate(buf, first, last)
  return helpers.await(function(done)
    git_changes.start(function()
      done(line_history.locate(buf, first, last))
    end)
  end)
end

local function read(place)
  local commits = {}
  local problem = helpers.await(function(done)
    line_history.read(place, "%h %s", function(commit)
      commits[#commits + 1] = commit
    end, done)
  end)
  return commits, problem
end

local function committed(parts, first, last)
  return { committed_range.find(parts, first, last) }
end

tests["selected lines are translated to the last commit"] = function()
  local added, changed, shorter, removed = { 0, 0, 1, 2 }, { 5, 1, 7, 3 }, { 10, 4, 14, 2 }, { 20, 3, 21, 0 }
  local parts = { added, changed, shorter, removed }
  helpers.equal({}, committed(parts, 1, 2))
  helpers.equal({ 1, 1 }, committed(parts, 2, 3))
  helpers.equal({ 5, 5 }, committed(parts, 7, 7))
  helpers.equal({}, committed(parts, 8, 9))
  helpers.equal({ 6, 6 }, committed(parts, 9, 10))
  helpers.equal({ 10, 10 }, committed(parts, 14, 14))
  helpers.equal({ 11, 13 }, committed(parts, 15, 15))
  helpers.equal({ 19, 23 }, committed(parts, 21, 22))
  helpers.equal({ 1, 99 }, committed({}, 1, 99))
end

tests["the history of lines follows a rename and unsaved edits above them"] = function()
  local dir, hashes = price_repo()
  local buf = editor.edit(dir .. "/a new.lua")
  api.nvim_buf_set_lines(buf, 0, 1, false, { "new", "new too", "one again" })
  local place = locate(buf, 5, 6)
  helpers.equal({ "HEAD", "a new.lua", 3, 4 }, { place.revision, place.path, place.first, place.last })
  local commits, problem = read(place)
  helpers.equal(nil, problem)
  helpers.equal({
    { "Rename", "a new.lua", "old.lua", 3 }, { "Shout three", "old.lua", "old.lua", 3 }, { "Create", "old.lua", nil, 3 },
  }, vim.tbl_map(function(commit)
    return { commit.entry:match(" (.*)$"), commit.path, commit.old_path, commit.lnum }
  end, commits))
  assert(vim.startswith(hashes[4], commits[1].hash))
  assert(commits[1].text:find("\n    Rename\n\n    It was old.\n\n", 1, true), commits[1].text)
  assert(commits[1].text:find("THREE!", 1, true) and not commits[1].text:find("ONE", 1, true), commits[1].text)
end

local function mac_repo()
  local dir = helpers.empty_repo()
  local function commit(name, text, message)
    local file = assert(io.open(dir .. "/" .. name, "wb"))
    file:write(text)
    file:close()
    return helpers.commit(dir, message)
  end
  commit("old.txt", "one\rtwo\rthree\rfour\rfive\r", "Create")
  commit("old.txt", "one\rtwo\rTHREE\rfour\rfive\r", "Shout three")
  helpers.git(dir, "switch", "--quiet", "--create", "side")
  commit("old.txt", "one\rtwo\rTHREE\rfour\rFIVE\r", "Shout five")
  helpers.git(dir, "switch", "--quiet", "main")
  commit("old.txt", "ONE\rtwo\rTHREE\rfour\rfive\r", "Shout one")
  helpers.git(dir, "merge", "--quiet", "--no-commit", "--strategy=ours", "side")
  commit("old.txt", "ONE\rtwo\rTHREE\rfour\rFIVE\r", "Merge side")
  helpers.git(dir, "mv", "old.txt", "a new.txt")
  commit("a new.txt", "ONE\rtwo\rTHREE!\rfour\rFIVE\r", "Rename")
  return dir
end

tests["the history of lines in a file with the line ends of an old Mac"] = function()
  local dir = mac_repo()
  local before = helpers.git(dir, "count-objects", "-v") .. helpers.git(dir, "for-each-ref")
  local buf = editor.edit(dir .. "/a new.txt")
  vim.cmd("edit ++fileformat=mac")
  helpers.equal({ "mac", 5 }, { vim.bo[buf].fileformat, api.nvim_buf_line_count(buf) })
  local function found(first, last)
    local place = locate(buf, first, last)
    local commits, problem = read(place)
    helpers.equal({ nil, 0 }, { problem, vim.fn.isdirectory(place.repository) })
    return commits, vim.tbl_map(function(commit)
      return { commit.entry:match(" (.*)$"), commit.path, commit.lnum }
    end, commits)
  end
  local commits, shown = found(3, 3)
  helpers.equal({
    { "Rename", "a new.txt", 3 }, { "Shout three", "old.txt", 3 }, { "Create", "old.txt", 3 },
  }, shown)
  assert(commits[1].text:find("THREE!", 1, true) and not commits[1].text:find("ONE", 1, true), commits[1].text)
  helpers.equal(vim.trim(helpers.git(dir, "rev-parse", "HEAD")):sub(1, #commits[1].hash), commits[1].hash)
  helpers.equal({ "Shout five", "Create" }, vim.tbl_map(function(commit)
    return commit[1]
  end, vim.tbl_filter(function(commit)
    return not commit[1]:find("^Merge")
  end, select(2, found(5, 5)))))
  api.nvim_buf_set_lines(buf, 0, 0, false, { "new" })
  helpers.equal("Shout one", select(2, found(2, 2))[1][1])
  helpers.equal(before, helpers.git(dir, "count-objects", "-v") .. helpers.git(dir, "for-each-ref"))
end

tests["the history of a renamed file that is not committed starts at the old name"] = function()
  local dir = price_repo()
  helpers.git(dir, "mv", "a new.lua", "newest.lua")
  local place = locate(editor.edit(dir .. "/newest.lua"), 2, 2)
  helpers.equal({ "a new.lua", 2, 2 }, { place.path, place.first, place.last })
end

tests["the history of lines in an old revision starts at that revision"] = function()
  local dir, hashes = price_repo()
  editor.close_everything()
  local buf = helpers.await(function(done)
    git_changes.start(function()
      done((require("diff.revision_buffer").open(origins.from_git(git_changes.repo(dir)), hashes[2], "old.lua")))
    end)
  end)
  vim.b[buf].repo_root = dir
  local commits = read(locate(buf, 1, 3))
  helpers.equal({ "Shout three", "Create" }, vim.tbl_map(function(commit)
    return commit.entry:match(" (.*)$")
  end, commits))
end

tests["the history of lines says why there is none"] = function()
  local dir = price_repo()
  local buf = editor.edit(dir .. "/a new.lua")
  api.nvim_buf_set_lines(buf, 0, 0, false, { "new" })
  helpers.equal({ nil, "The selected lines are not committed yet" }, { locate(buf, 1, 1) })
  helpers.write(dir .. "/fresh.lua", { "fresh" })
  helpers.equal({ nil, "fresh.lua is not committed yet" }, { locate(editor.edit(dir .. "/fresh.lua"), 1, 1) })
  local outside = vim.fn.tempname()
  helpers.write(outside .. "/lonely.lua", { "lonely" })
  buf = editor.edit(outside .. "/lonely.lua")
  helpers.equal({ nil, "lonely.lua is not in a Git repository" }, { locate(buf, 1, 1) })
end

tests["commits are read from any pieces of the output"] = function()
  local output = "\0" .. "\27[33mabc1\27[m Two\0commit abc1\0Two\n\0\n\ndiff --git a/x b/y\n--- a/x\n+++ b/y\n"
    .. "\27[36m@@ -4,2 +5,2 @@\27[m\n same\n\27[31m-old\27[m\n\27[32m+new\27[m\n"
    .. "\0abc2 Merge\0commit abc2\0Merge\n\0\n\0abc3 One\0commit abc3\0One\n\0"
  for _, size in ipairs({ 1, 7, #output }) do
    local commits = {}
    local parse = line_history.parser("y", function(commit)
      commits[#commits + 1] = commit
    end)
    for at = 1, #output, size do
      parse(output:sub(at, at + size - 1))
    end
    parse(nil)
    helpers.equal({ "abc1", "abc2", "abc3" }, vim.tbl_map(function(commit) return commit.hash end, commits))
    helpers.equal({ "y", "x", 6 }, { commits[1].path, commits[1].old_path, commits[1].lnum })
    helpers.equal({ "x" }, { commits[2].path, commits[2].lnum })
    assert(commits[2].text:find("no diff for a merge", 1, true))
  end
end

local function with_picker(run)
  local picker = { entries = {} }
  package.loaded["fzf-lua.shell"] = { stringify_data = function(show) return show end }
  package.loaded["fzf-lua"] = {
    git_commits = function(opts)
      picker.opts = opts
      opts.cmd(function(entry)
        picker.done = entry == nil
        picker.entries[#picker.entries + 1] = entry
      end)
    end,
  }
  local ok, problem = xpcall(run, debug.traceback, picker)
  package.loaded["fzf-lua"], package.loaded["fzf-lua.shell"] = nil, nil
  assert(ok, problem)
end

tests["a commit from the history of a selection opens at the changed line"] = function()
  local dir = price_repo()
  editor.edit(dir .. "/a new.lua")
  with_picker(function(picker)
    editor.press("4GVk gh")
    editor.wait_for("list of commits", function() return picker.done end)
    helpers.equal(3, #picker.entries)
    local plain = vim.tbl_map(function(entry) return (entry:gsub("\27%[[%d;]*m", "")) end, picker.entries)
    assert(plain[2]:find("^%x+ %(.* ago%) +Shout three <Ann>$"), plain[2])
    assert(picker.opts.preview({ plain[2] }):find("Shout three", 1, true))
    helpers.equal("", picker.opts.preview({}))
    picker.opts.winopts.on_close()
    picker.opts.actions.enter.fn({ plain[2] })
    editor.wait_for("opened commit", function()
      return api.nvim_buf_get_name(0):find("old.lua", 1, true) ~= nil and vim.fn.line(".") == 3
    end)
  end)
  helpers.equal({ "old.lua" }, vim.tbl_map(function(entry)
    return entry.path
  end, require("diff.registry").current_panel().entries))
end

tests["the history of a selection needs a file"] = function()
  editor.close_everything()
  helpers.equal({ "No file to show history for" }, editor.with_messages(function()
    editor.press("V gh")
  end))
  helpers.equal("n", vim.fn.mode())
end

return tests
