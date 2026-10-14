local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local names = require("git.repo.names")
local refs = require("git.repo.refs")
local log = require("git.repo.log")
local M = {}

function M.find(repo, args)
  local config = refs.config(repo)
  local branch, remotes = refs.branch(repo, args.branch or refs.head(repo).branch), refs.remote_names(config)
  local upstream_remote = branch.remote ~= "." and branch.remote or nil
  local remote = args.remote or config["branch." .. branch.name .. ".pushremote"] or config["remote.pushdefault"]
    or upstream_remote or remotes[1]
  if not remote then
    fail("This repository has no remote to push to.", "no_remote")
  end
  local upstream_name = remote == upstream_remote and branch.remote_ref and names.short(branch.remote_ref)
  local target = args.target or upstream_name or branch.name
  local tracking = "refs/remotes/" .. remote .. "/" .. names.valid(target)
  return {
    branch = branch.name, hash = branch.hash, remote = names.plain(remote, "remote"), target = target,
    name = remote .. "/" .. target, ref = tracking, expected = refs.hash_of(repo, tracking),
    sets_upstream = not branch.upstream or upstream_remote == nil,
    other_name = not args.target and target ~= branch.name,
  }
end

function M.compare(repo, args)
  local target = M.find(repo, args)
  if target.expected then
    target.ahead, target.behind = log.distance(repo, target.expected, target.hash)
  else
    local count = process.read(repo, { "rev-list", "--count", target.hash, "--not", "--remotes=" .. target.remote })
    target.ahead, target.behind = tonumber((count:match("%d+"))), 0
  end
  return target
end

return M
