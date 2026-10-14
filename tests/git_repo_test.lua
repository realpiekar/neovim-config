local git_repo = require("git.repo")
local helpers = require("helpers")
local tests = {}

local function open(dir)
  local repo, problem = helpers.await(function(done)
    git_repo.open(dir, done)
  end)
  assert(repo, problem)
  return repo
end

local function call(repo, name, ...)
  local args = { ... }
  return helpers.await(function(done)
    args[#args + 1] = done
    repo[name](repo, unpack(args))
  end)
end

local function did(repo, name, args)
  local result, problem = call(repo, name, args)
  assert(result, problem)
  return result
end

local function refused(repo, name, args)
  local result, _, reason = call(repo, name, args)
  helpers.equal(nil, result)
  return reason
end

local function subjects(dir, revision)
  return vim.split(helpers.git(dir, "log", "--format=%s", revision or "HEAD"), "\n")
end

local function line_of_commits(count)
  local dir, hashes = helpers.empty_repo(), {}
  for index = 1, count do
    helpers.write(dir .. "/file" .. index .. ".txt", { "content " .. index })
    hashes[index] = helpers.commit(dir, "Commit " .. index)
  end
  return dir, hashes, open(dir)
end

tests["opening a folder outside a repository fails"] = function()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  local repo, problem = helpers.await(function(done)
    git_repo.open(dir, done)
  end)
  helpers.equal(nil, repo)
  assert(problem:find("not a git repository", 1, true), problem)
end

tests["names are checked like Git does"] = function()
  helpers.equal(nil, git_repo.name_error("feature/new-window"))
  for _, name in ipairs({ "", "-x", "a b", "a..b", "a.lock", "/a", "a/", "HEAD", "a/.b" }) do
    assert(git_repo.name_error(name), name .. " was accepted")
  end
end

tests["refs list branches, tags and the head"] = function()
  local repo = open(helpers.sample_repo())
  local refs = call(repo, "refs")
  helpers.equal("main", refs.head.branch)
  helpers.equal({ "main", "feature" }, vim.tbl_map(function(branch)
    return branch.name
  end, refs.locals))
  helpers.equal("v1", refs.tags[1].name)
end

tests["changes describe the working tree"] = function()
  local dir = helpers.sample_repo()
  local changes = call(open(dir), "changes", dir)
  local status = {}
  for _, file in ipairs(changes) do
    status[file.path] = file.status
  end
  helpers.equal({
    ["removed.txt"] = "D", ["src/fresh.lua"] = "?", ["src/new_name.lua"] = "R", ["src/query.sql"] = "M", ["src/report.lua"] = "M",
  }, status)
end

tests["the log streams commits from newest to oldest"] = function()
  local _, hashes, repo = line_of_commits(3)
  local seen = {}
  call(repo, "log", {}, function(batch)
    for _, commit in ipairs(batch) do
      seen[#seen + 1] = commit.hash
    end
  end)
  helpers.equal({ hashes[3], hashes[2], hashes[1] }, seen)
end

tests["a branch is created, renamed and deleted"] = function()
  local dir, hashes, repo = line_of_commits(2)
  did(repo, "create_branch", { name = "topic", start = "HEAD~1" })
  helpers.equal(hashes[1], helpers.git(dir, "rev-parse", "topic"))
  did(repo, "rename_branch", { name = "topic", new_name = "renamed" })
  did(repo, "delete_branch", { name = "renamed", expected = hashes[1] })
  helpers.equal("main", helpers.git(dir, "branch", "--format=%(refname:short)"))
end

tests["deleting unmerged work asks first"] = function()
  local dir, _, repo = line_of_commits(1)
  did(repo, "create_branch", { name = "topic", start = "HEAD", checkout = true })
  helpers.write(dir .. "/topic.txt", { "only here" })
  local hash = helpers.commit(dir, "Only on topic")
  did(repo, "checkout", { ref = "refs/heads/main" })
  local args = { name = "topic", expected = hash }
  helpers.equal("losses", refused(repo, "delete_branch", args))
  args.accepted = call(repo, "losses", "delete_branch", args)
  did(repo, "delete_branch", args)
  helpers.equal("main", helpers.git(dir, "branch", "--format=%(refname:short)"))
end

tests["an action on a moved branch is refused"] = function()
  local dir, hashes, repo = line_of_commits(2)
  helpers.equal("changed", refused(repo, "reset", { target = hashes[1], mode = "hard", current = "main", expected = hashes[1] }))
  helpers.equal(hashes[2], helpers.git(dir, "rev-parse", "HEAD"))
end

tests["a hard reset lists the files it would lose"] = function()
  local dir, hashes, repo = line_of_commits(2)
  helpers.write(dir .. "/file1.txt", { "edited" })
  local args = { target = hashes[1], mode = "hard", current = "main", expected = hashes[2] }
  helpers.equal("losses", refused(repo, "reset", args))
  args.accepted = call(repo, "losses", "reset", args)
  did(repo, "reset", args)
  helpers.equal(hashes[1], helpers.git(dir, "rev-parse", "HEAD"))
end

tests["commits are squashed and the squash is undone"] = function()
  local dir, hashes, repo = line_of_commits(4)
  local args = { hashes = { hashes[2], hashes[3] } }
  local plan = call(repo, "rewrite_plan", args)
  helpers.equal("main", plan.branch)
  helpers.equal("Commit 2\n\nCommit 3", plan.message)
  local result = did(repo, "rewrite", {
    branch = plan.branch, expected = plan.tip, hashes = plan.hashes, message = "Both", accepted = plan.lines,
  })
  helpers.equal({ "Commit 4", "Both", "Commit 1" }, subjects(dir))
  helpers.equal("", helpers.git(dir, "diff", hashes[4], "HEAD"))
  did(repo, "undo_rewrite", { branch = "main", target = result.previous, expected = result.tip })
  helpers.equal(hashes[4], helpers.git(dir, "rev-parse", "HEAD"))
end

tests["chosen files are committed and the commit is undone"] = function()
  local dir = helpers.sample_repo()
  local repo = open(dir)
  local before = helpers.git(dir, "rev-parse", "HEAD")
  local files = vim.tbl_filter(function(file)
    return file.path == "src/query.sql"
  end, call(repo, "changes", dir))
  local result = did(repo, "commit_files", { path = dir, branch = "main", files = files, message = "Ask for phones" })
  helpers.equal("src/query.sql", helpers.git(dir, "show", "--format=", "--name-only", "HEAD"))
  helpers.equal("R  src/old_name.lua -> src/new_name.lua", helpers.git(dir, "status", "--short", "--", "src/old_name.lua", "src/new_name.lua"))
  did(repo, "undo_commit", { path = dir, branch = "main", target = result.before, expected = result.commit, unstaged = { "src/query.sql" } })
  helpers.equal(before, helpers.git(dir, "rev-parse", "HEAD"))
end

tests["a cherry-pick that conflicts can be aborted"] = function()
  local dir, _, repo = line_of_commits(1)
  did(repo, "create_branch", { name = "topic", start = "HEAD", checkout = true })
  helpers.write(dir .. "/file1.txt", { "topic" })
  local picked = helpers.commit(dir, "Topic version")
  did(repo, "checkout", { ref = "refs/heads/main" })
  helpers.write(dir .. "/file1.txt", { "main" })
  local before = helpers.commit(dir, "Main version")
  call(repo, "cherry_pick", { hashes = { picked } })
  helpers.equal("UU file1.txt", helpers.git(dir, "status", "--short"))
  local args = {}
  args.accepted = call(repo, "losses", "abort_operation", args)
  did(repo, "abort_operation", args)
  helpers.equal(before, helpers.git(dir, "rev-parse", "HEAD"))
  helpers.equal("", helpers.git(dir, "status", "--short"))
end

tests["a merge and a rebase move the branch"] = function()
  local dir, _, repo = line_of_commits(1)
  did(repo, "create_branch", { name = "topic", start = "HEAD", checkout = true })
  helpers.write(dir .. "/topic.txt", { "topic" })
  helpers.commit(dir, "Topic")
  did(repo, "checkout", { ref = "refs/heads/main" })
  helpers.write(dir .. "/main.txt", { "main" })
  helpers.commit(dir, "Main")
  did(repo, "checkout", { ref = "refs/heads/topic" })
  did(repo, "rebase", { onto = "refs/heads/main" })
  helpers.equal({ "Topic", "Main", "Commit 1" }, subjects(dir))
  did(repo, "checkout", { ref = "refs/heads/main" })
  did(repo, "merge", { ref = "refs/heads/topic" })
  helpers.equal({ "Topic", "Main", "Commit 1" }, subjects(dir))
end

tests["a stash is pushed and popped"] = function()
  local dir, _, repo = line_of_commits(1)
  helpers.write(dir .. "/file1.txt", { "edited" })
  local result = did(repo, "stash_push", { message = "later" })
  helpers.equal("", helpers.git(dir, "status", "--short"))
  did(repo, "stash_pop", { hash = result.hash })
  helpers.equal("M file1.txt", helpers.git(dir, "status", "--short"))
end

tests["a worktree is added, locked and removed"] = function()
  local dir, _, repo = line_of_commits(1)
  local path = did(repo, "worktree_add", { path = dir .. "-tree", new_branch = "topic", start = "HEAD" }).path
  helpers.equal(2, #call(repo, "worktrees"))
  did(repo, "worktree_lock", { path = path, reason = "in use" })
  helpers.equal("locked", refused(repo, "worktree_remove", { path = path }))
  did(repo, "worktree_unlock", { path = path })
  did(repo, "worktree_remove", { path = path })
  helpers.equal(dir, helpers.git(dir, "worktree", "list", "--porcelain"):match("^worktree ([^\n]+)\n[^\n]+\n[^\n]+$"))
end

tests["push, fetch and pull work with a remote"] = function()
  local dir, hashes, repo = line_of_commits(1)
  local remote = vim.fn.tempname()
  helpers.git(dir, "init", "--quiet", "--bare", "--initial-branch=main", remote)
  helpers.git(dir, "remote", "add", "origin", remote)
  did(repo, "push", { branch = "main" })
  helpers.equal(hashes[1], helpers.git(remote, "rev-parse", "main"))
  local other = vim.fn.tempname()
  helpers.git(dir, "clone", "--quiet", remote, other)
  helpers.write(other .. "/other.txt", { "other" })
  local newer = helpers.commit(other, "From another clone")
  helpers.git(other, "push", "--quiet", "origin", "main")
  did(repo, "fetch", {})
  helpers.equal(newer, helpers.git(dir, "rev-parse", "origin/main"))
  did(repo, "pull", { branch = "main" })
  helpers.equal(newer, helpers.git(dir, "rev-parse", "main"))
end

local function conflicting_branches()
  local dir, _, repo = line_of_commits(1)
  did(repo, "create_branch", { name = "topic", start = "HEAD", checkout = true })
  helpers.write(dir .. "/file1.txt", { "topic" })
  helpers.commit(dir, "Topic version")
  did(repo, "checkout", { ref = "refs/heads/main" })
  helpers.write(dir .. "/file1.txt", { "main" })
  helpers.commit(dir, "Main version")
  return dir, repo
end

tests["a stopped rebase goes on after the conflict is resolved"] = function()
  local dir, repo = conflicting_branches()
  did(repo, "checkout", { ref = "refs/heads/topic" })
  local args = { onto = "refs/heads/main" }
  helpers.equal({ "file1.txt" }, did(repo, "rebase", args).conflicts)
  helpers.equal("operation", refused(repo, "reset", { target = "HEAD", mode = "soft" }))
  helpers.equal("unresolved", refused(repo, "continue_operation", {}))
  helpers.write(dir .. "/file1.txt", { "both" })
  did(repo, "continue_operation", {})
  helpers.equal({ "Topic version", "Main version", "Commit 1" }, subjects(dir))
end

tests["a smart checkout takes the changes along"] = function()
  local dir, hashes, repo = line_of_commits(2)
  helpers.write(dir .. "/file1.txt", { "edited" })
  did(repo, "smart_checkout", { ref = hashes[1] })
  helpers.equal(hashes[1], helpers.git(dir, "rev-parse", "HEAD"))
  helpers.equal("M file1.txt", helpers.git(dir, "status", "--short"))
  helpers.equal("", helpers.git(dir, "stash", "list"))
end

tests["a smart checkout that conflicts keeps the stash"] = function()
  local dir, repo = conflicting_branches()
  helpers.write(dir .. "/file1.txt", { "edited" })
  helpers.equal("local_changes", refused(repo, "checkout", { ref = "refs/heads/topic" }))
  local result = did(repo, "smart_checkout", { ref = "refs/heads/topic" })
  helpers.equal({ "file1.txt" }, result.conflicts)
  helpers.equal(helpers.git(dir, "rev-parse", "stash@{0}"), result.stash)
end

tests["a merge does not overwrite an ignored file"] = function()
  local dir, _, repo = line_of_commits(1)
  did(repo, "create_branch", { name = "topic", start = "HEAD", checkout = true })
  helpers.write(dir .. "/note.log", { "from topic" })
  helpers.commit(dir, "Add a log")
  did(repo, "checkout", { ref = "refs/heads/main" })
  helpers.write(dir .. "/.gitignore", { "*.log" })
  helpers.commit(dir, "Ignore logs")
  helpers.write(dir .. "/note.log", { "mine" })
  helpers.equal("untracked_files", refused(repo, "merge", { ref = "refs/heads/topic" }))
  helpers.equal({ "mine" }, vim.fn.readfile(dir .. "/note.log"))
end

tests["a tag is created and deleted"] = function()
  local dir, hashes, repo = line_of_commits(1)
  did(repo, "create_tag", { name = "v1", message = "First" })
  helpers.equal("tag", helpers.git(dir, "cat-file", "-t", "v1"))
  helpers.equal("changed", refused(repo, "delete_tag", { name = "v1", expected = ("0"):rep(40) }))
  did(repo, "delete_tag", { name = "v1", expected = hashes[1] })
  helpers.equal("", helpers.git(dir, "tag"))
end

tests["a forced push asks before it replaces commits"] = function()
  local dir, hashes, repo = line_of_commits(2)
  local remote = vim.fn.tempname()
  helpers.git(dir, "init", "--quiet", "--bare", "--initial-branch=main", remote)
  helpers.git(dir, "remote", "add", "origin", remote)
  did(repo, "push", {})
  helpers.git(dir, "reset", "--quiet", "--hard", hashes[1])
  helpers.equal("rejected", refused(repo, "push", {}))
  local args = { force = true, expected = hashes[2] }
  helpers.equal("losses", refused(repo, "push", args))
  args.accepted = call(repo, "losses", "push", args)
  helpers.equal("1 commit on origin/main exists nowhere else:", args.accepted[1])
  did(repo, "push", args)
  helpers.equal(hashes[1], helpers.git(remote, "rev-parse", "main"))
end

tests["only one action runs at a time"] = function()
  local dir, _, repo = line_of_commits(1)
  local first, second
  repo:create_branch({ name = "one" }, function(result)
    first = result
  end)
  repo:create_branch({ name = "two" }, function(_, _, reason)
    second = reason
  end)
  assert(git_repo.is_acting())
  assert(vim.wait(60000, function()
    return not git_repo.is_acting()
  end, 5))
  helpers.equal("one", first.branch)
  helpers.equal("busy", second)
  helpers.equal("main\none", helpers.git(dir, "branch", "--format=%(refname:short)"))
end

tests["a stopped reading reports nothing"] = function()
  local _, _, repo = line_of_commits(1)
  local arrived = false
  repo:worktrees(function()
    arrived = true
  end).stop()
  call(repo, "worktrees")
  helpers.equal(false, arrived)
end

return tests
