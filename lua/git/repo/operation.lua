local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local files = require("git.repo.files")
local git_dir = require("git.git_dir")
local status = require("git.repo.status")
local M = {}

M.titles = {
  rebase = "A rebase", merge = "A merge", ["cherry-pick"] = "A cherry-pick", revert = "A revert", am = "Applying patches",
  bisect = "A bisect",
}
M.picks_command = {
  "for-each-ref", "--include-root-refs", "--format=%(refname)", "CHERRY_PICK_HEAD", "REVERT_HEAD",
}

function M.hides_picks(dir)
  return files.exists(dir .. "/reftable") and not git_dir.operation(dir)
end

function M.hidden_pick(result)
  return ({ CHERRY_PICK_HEAD = "cherry-pick", REVERT_HEAD = "revert" })[process.line(result)]
end

function M.current(repo)
  if M.hides_picks(repo.git_dir) then
    return M.hidden_pick(process.run(repo.root, M.picks_command))
  end
  return (git_dir.operation(repo.git_dir))
end

function M.refuse_during(repo)
  local operation = M.current(repo)
  if operation then
    fail(M.titles[operation] .. " is in progress here. Continue or abort it first.", "operation")
  end
end

function M.refuse_unfinished(repo)
  M.refuse_during(repo)
  if #status.unmerged_files(repo) > 0 then
    fail("There are unresolved conflicts here. Resolve them first.", "operation")
  end
end

return M
