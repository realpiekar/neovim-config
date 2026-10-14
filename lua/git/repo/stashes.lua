local process = require("git.repo.process")
local parse = require("git.repo.parse")
local log = require("git.repo.log")
local M = {}

M.list_command = { "stash", "list", "-z", "--format=" .. parse.stash_format }

function M.list(repo)
  return parse.stashes(process.read(repo, M.list_command))
end

function M.show(repo, hash)
  local stash = log.details(repo, hash)
  local untracked = stash.parents[3]
  if untracked then
    for _, file in ipairs(log.details(repo, untracked).files) do
      file.status, file.untracked = "?", true
      stash.files[#stash.files + 1] = file
    end
  end
  return stash
end

return M
