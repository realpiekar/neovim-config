local helpers = require("helpers")
local task = require("git.repo.task")
local parse = require("git.repo.parse")
local names = require("git.repo.names")
local messages = require("git.repo.messages")
local sections = require("git.repo.losses.sections")
local tests = {}

local function parsed(work)
  local result, problem = helpers.await(function(done)
    task.start(work, done)
  end)
  assert(result, problem)
  return result
end

local function zero_ended(...)
  return table.concat({ ... }, "\0") .. "\0"
end

tests["the status of changed, renamed, conflicted and new files"] = function()
  local text = zero_ended(
    "1 .M N... 100644 100644 100644 aaa bbb with space.txt",
    "1 MD N... 100644 100644 000000 aaa bbb gone.txt",
    "2 R. N... 100644 100644 100644 aaa aaa R100 new.txt", "old.txt",
    "u UU N... 100644 100644 100644 100644 aaa bbb ccc both.txt",
    "1 .M S.M. 160000 160000 160000 aaa aaa library",
    "? new folder/",
    "! ignored.log"
  )
  local files = parsed(function()
    return parse.status(text)
  end)
  local short = vim.tbl_map(function(file)
    return ("%s %s%s%s"):format(file.status, file.staged and "S" or "-", file.modified and "M" or "-", " " .. file.path)
  end, files)
  helpers.equal({
    "M -M with space.txt", "D SM gone.txt", "R S- new.txt", "U -- both.txt", "M -M library", "? -- new folder/", "! -- ignored.log",
  }, short)
  helpers.equal("old.txt", files[3].old_path)
  helpers.equal("UU", files[4].conflict)
  helpers.equal({ true, true }, { files[5].submodule, files[5].own_history })
  helpers.equal({ true, true }, { files[6].untracked, files[6].own_history })
end

tests["the worktree list with a detached, a locked and a bare folder"] = function()
  local text = table.concat({
    "worktree /repo", "bare", "",
    "worktree /one", "HEAD 1111", "branch refs/heads/feature/one", "locked in use", "",
    "worktree /two", "HEAD 0000", "detached", "",
  }, "\n")
  helpers.equal({
    { path = "/repo", main = true, detached = false, bare = true },
    { path = "/one", main = false, detached = false, hash = "1111", branch = "feature/one", ref = "refs/heads/feature/one",
      locked = true, reason = "in use" },
    { path = "/two", main = false, detached = true },
  }, parse.worktrees(text, "\n"))
end

tests["the refs with an upstream, a remote head and an annotated tag"] = function()
  local text = zero_ended("refs/heads/main", "aaa", "commit", "", "", "10", "", "refs/remotes/origin/main", "ahead 2, behind 1", "/repo") .. "\n"
    .. zero_ended("refs/heads/old", "aaa", "commit", "", "", "10", "", "refs/remotes/origin/old", "gone", "") .. "\n"
    .. zero_ended("refs/remotes/origin/HEAD", "aaa", "commit", "", "", "10", "refs/remotes/origin/main", "", "", "") .. "\n"
    .. zero_ended("refs/tags/v1", "bbb", "tag", "aaa", "commit", "20", "", "", "", "") .. "\n"
    .. zero_ended("refs/tags/tree", "ccc", "tree", "", "", "", "", "", "", "") .. "\n"
  local found = parsed(function()
    return parse.refs(text)
  end)
  helpers.equal({ 2, 1, "/repo" }, { found.locals[1].ahead, found.locals[1].behind, found.locals[1].worktree })
  helpers.equal({ gone = true }, { gone = found.locals[2].gone, ahead = found.locals[2].ahead })
  helpers.equal({ ["refs/remotes/origin/HEAD"] = "refs/remotes/origin/main" }, found.remote_heads)
  helpers.equal({}, found.remotes)
  helpers.equal({ { ref = "refs/tags/v1", name = "v1", hash = "aaa", object = "bbb", annotated = true, time = 20 } }, found.tags)
end

tests["a commit with its files and line counts"] = function()
  local text = zero_ended("abc", "p1 p2", "Ann", "ann@x", "10", "Bob", "bob@x", "20", "Title\n\nBody\n\n") .. "\n"
    .. zero_ended(":100644 100644 aaa bbb M", "one.txt", ":100644 100644 aaa bbb R090", "old.txt", "new.txt",
      "3\t1\tone.txt", "-\t-\t", "old.txt", "new.txt")
  local commit = parsed(function()
    return parse.commit(text)
  end)
  helpers.equal({ "p1", "p2" }, commit.parents)
  helpers.equal({ "Title", "Title\n\nBody" }, { commit.subject, commit.message })
  helpers.equal({
    { path = "one.txt", status = "M", added = 3, removed = 1, binary = false },
    { path = "new.txt", old_path = "old.txt", status = "R", binary = true },
  }, commit.files)
end

tests["an unfinished record waits for the rest of the text"] = function()
  local seen = {}
  local text = zero_ended("a", "b") .. "\n" .. "c\0d"
  local rest = parsed(function()
    return text:sub(parse.records(text, 2, function(record)
      seen[#seen + 1] = record
    end))
  end)
  helpers.equal({ { "a", "b" } }, seen)
  helpers.equal("c\0d", rest)
end

tests["the settings with a value, without one and with many lines"] = function()
  helpers.equal({ ["user.name"] = "Ann", ["core.bare"] = "true", ["alias.x"] = "a\nb" },
    parse.config(zero_ended("user.name\nAnn", "core.bare", "alias.x\na\nb")))
end

tests["the longest matching remote is taken from a branch name"] = function()
  helpers.equal({ "team/fork", "topic" }, { names.split_remote("team/fork/topic", { "team", "team/fork" }) })
  helpers.equal({ "unknown", "a/b" }, { names.split_remote("unknown/a/b", { "origin" }) })
end

tests["a message loses trailing spaces and outer empty lines"] = function()
  helpers.equal("Title\n\nBody", messages.tidy("\n\nTitle  \n\nBody\t\n\n"))
  helpers.equal("", messages.tidy(nil))
end

tests["long losses are cut and the token follows every item"] = function()
  local function lines(count)
    local items = {}
    for index = 1, count do
      items[index] = { mark = tostring(index), text = "item " .. index }
    end
    return sections.describe({ { items = items, one = "thing:", many = "things:" }, { items = {}, one = "none", many = "none" } })
  end
  helpers.equal("1 thing:", lines(1)[1])
  helpers.equal({ "13 things:", "  item 12", "  and 1 more" }, { lines(13)[1], lines(13)[13], lines(13)[14] })
  helpers.equal(nil, lines(0).token)
  assert(lines(13).token ~= lines(14).token)
end

return tests
