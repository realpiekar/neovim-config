local helpers = require("helpers")
local repo_watcher = require("git.repo_watcher")
local equal, git = helpers.equal, helpers.git
local tests = {}

local function committed_repo()
  local root = helpers.empty_repo()
  helpers.write(root .. "/notes.txt", { "first" })
  helpers.commit(root, "First")
  return { toplevel = root, gitdir = root .. "/.git", commondir = root .. "/.git" }
end

local function counter(calls, name)
  calls[name] = 0
  return function()
    calls[name] = calls[name] + 1
  end
end

tests["every listener of a repository hears about a change until it leaves"] = function()
  local repo, calls = committed_repo(), {}
  repo_watcher.watch(repo, "one", counter(calls, "one"))
  repo_watcher.watch(repo, "two", counter(calls, "two"))
  git(repo.toplevel, "switch", "--quiet", "--create", "topic")
  repo_watcher.check_root(repo.toplevel)
  equal({ one = 1, two = 1 }, calls)
  repo_watcher.unwatch(repo.gitdir, "one")
  git(repo.toplevel, "switch", "--quiet", "main")
  repo_watcher.check_root(repo.toplevel)
  equal({ one = 1, two = 2 }, calls)
  repo_watcher.unwatch(repo.gitdir, "two")
  git(repo.toplevel, "switch", "--quiet", "topic")
  repo_watcher.check_root(repo.toplevel)
  equal({ one = 1, two = 2 }, calls)
end

tests["the start and the end of an operation are changes"] = function()
  local repo, calls = committed_repo(), {}
  repo_watcher.watch(repo, "test", counter(calls, "test"))
  helpers.write(repo.gitdir .. "/MERGE_HEAD", { ("1"):rep(40) })
  repo_watcher.check_root(repo.toplevel)
  equal(1, calls.test)
  vim.fn.delete(repo.gitdir .. "/MERGE_HEAD")
  repo_watcher.check_root(repo.toplevel)
  equal(2, calls.test)
  repo_watcher.unwatch(repo.gitdir, "test")
end

tests["a change made by another program is noticed without a check"] = function()
  local repo, calls = committed_repo(), {}
  repo_watcher.watch(repo, "test", counter(calls, "test"))
  git(repo.toplevel, "switch", "--quiet", "--create", "topic")
  assert(vim.wait(60000, function()
    return calls.test > 0
  end, 10), "nothing was noticed")
  repo_watcher.unwatch(repo.gitdir, "test")
end

return tests
