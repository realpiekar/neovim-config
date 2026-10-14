local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local status = require("git.repo.status")
local operation = require("git.repo.operation")
local M = {}

function M.refusal_reason(text)
  if text:find("untracked working tree files would be", 1, true) then
    return "untracked_files"
  elseif text:find("would be overwritten by", 1, true) or text:find("You have unstaged changes", 1, true)
    or text:find("index contains uncommitted changes", 1, true) then
    return "local_changes"
  end
end

local function empty_step(repo)
  local current = operation.current(repo)
  return (current == "cherry-pick" or current == "revert") and #status.unmerged_files(repo) == 0
    and process.run(repo.root, { "diff-index", "--cached", "--quiet", "HEAD", "--" }).code == 0 and current
end

function M.settled(repo, result)
  local skipped, step = 0, result.code ~= 0 and empty_step(repo)
  while step do
    result, skipped = process.act(repo, { step, "--skip" }), skipped + 1
    step = result.code ~= 0 and empty_step(repo)
  end
  local text = process.message_of(result)
  if result.code == 0 then
    return { output = text, skipped = skipped }
  end
  local conflicts = vim.tbl_map(function(file)
    return file.path
  end, status.unmerged_files(repo))
  if #conflicts > 0 then
    return { output = text, conflicts = conflicts, operation = operation.current(repo), skipped = skipped }
  end
  fail(text, operation.current(repo) and "stopped" or M.refusal_reason(text))
end

return M
