local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local parse = require("git.repo.parse")
local names = require("git.repo.names")
local refs = require("git.repo.refs")
local log = require("git.repo.log")
local worktrees = require("git.repo.worktrees")
local overwrites = require("git.repo.overwrites")
local outcome = require("git.repo.outcome")
local push_target = require("git.repo.push_target")
local plural = require("text").plural
local M = {}

local fetch_silence = 45000

local function ssh_command(config)
  local ssh = vim.env.GIT_SSH_COMMAND or config["core.sshcommand"]
  if not ssh and vim.env.GIT_SSH or ssh and ssh:find("plink", 1, true) then
    return ssh
  end
  return (ssh or "ssh") .. " -o BatchMode=yes -o ConnectTimeout=15 -o ServerAliveInterval=15 -o ServerAliveCountMax=3"
end

local function talk_to_server(repo, args, silence)
  local full = { "-c", "http.lowSpeedLimit=1", "-c", "http.lowSpeedTime=45" }
  return process.act(repo, vim.list_extend(full, args), {
    silence = silence, env = { GIT_SSH_COMMAND = ssh_command(refs.config(repo)) },
  })
end

local function remote_branches(repo)
  return (parse.plain_refs(process.read(repo, { "for-each-ref", "--format=" .. parse.plain_ref_format, "refs/remotes" })))
end

local function fetch(repo, remote)
  if #refs.remotes(repo) == 0 then
    fail("This repository has no remote to fetch from.", "no_remote")
  end
  local before = remote_branches(repo)
  local source = remote and names.plain(remote, "remote") or "--all"
  local args = { "fetch", "--prune", "--no-recurse-submodules", "--progress", source }
  local result = process.must(talk_to_server(repo, args, fetch_silence))
  local after, pruned, changed = remote_branches(repo), {}, 0
  for ref, hash in vim.spairs(before) do
    if not after[ref] then
      pruned[#pruned + 1] = { name = names.short(ref), hash = hash }
    end
  end
  for ref, hash in pairs(after) do
    changed = changed + (before[ref] ~= hash and 1 or 0)
  end
  return { output = process.message_of(result), pruned = pruned, changed = changed }
end

function M.fetch(repo, args)
  return fetch(repo, args.remote)
end

local function rebasing_worktree(repo, name)
  for _, tree in ipairs(worktrees.list(repo)) do
    if tree.operation_branch == name then
      return tree
    end
  end
end

local function forward(repo, branch, target)
  if not branch.worktree then
    local args = { "update-ref", "-m", "pull: Fast-forward", branch.ref, target, branch.hash }
    process.must(process.act(repo, args), "changed")
    return
  end
  overwrites.refuse_ignored(branch.worktree, overwrites.changed_paths(repo, branch.hash, target))
  local result = process.act(repo, { "merge", "--ff-only", target }, { cwd = branch.worktree })
  local text = process.message_of(result)
  if result.code ~= 0 and branch.worktree ~= repo.root then
    fail(branch.name .. " is checked out in " .. branch.worktree .. ". Git says there:\n" .. text, "other_worktree")
  end
  process.must(result, outcome.refusal_reason(text))
end

function M.pull(repo, args)
  local name = args.branch or refs.head(repo).branch
  if not name then
    fail("No branch is checked out here.")
  end
  local branch = refs.branch(repo, name)
  if not branch.upstream then
    fail(name .. " does not track a remote branch.", "no_upstream")
  elseif rebasing_worktree(repo, name) then
    fail(name .. " is being rebased in " .. rebasing_worktree(repo, name).path .. ".", "operation")
  end
  if branch.remote ~= "." then
    fetch(repo, branch.remote)
  end
  local target = refs.existing(repo, branch.upstream)
  branch = refs.branch(repo, name)
  local ahead, behind = log.distance(repo, target, branch.hash)
  if behind == 0 then
    return { branch = name, updated = 0 }
  elseif ahead > 0 then
    fail(("%s and %s have both moved: %s here, %s there. Merge or rebase instead."):format(
      name, names.short(branch.upstream), plural(ahead, "commit"), plural(behind, "commit")), "diverged")
  end
  forward(repo, branch, target)
  return { branch = name, updated = behind, from = branch.hash, to = target }
end

local function push_text(result)
  local lines = {}
  for line in result.stdout:gmatch("[^\n]+") do
    local flag, target, summary = line:match("^([ +*!=-])\t[^\t]*:([^\t]*)\t(.*)$")
    if flag == "!" then
      lines[#lines + 1] = names.short(target) .. ": " .. summary
    elseif not flag and line ~= "Done" and not vim.startswith(line, "To ") then
      lines[#lines + 1] = line
    end
  end
  return process.message_of({
    stdout = result.stderr, stderr = table.concat(lines, "\n"), code = result.code, silent = result.silent,
  })
end

local function fail_to_push(result, name)
  if result.stdout:find("(stale info)", 1, true) then
    fail("Somebody changed " .. name .. " on the server since the last fetch. Nothing was changed there.\n"
      .. "Fetch, look at it again, and repeat.", "rejected")
  end
  local reason = result.stdout:find("[remote rejected]", 1, true) and "remote_rejected"
    or result.stdout:find("[rejected]", 1, true) and "rejected" or nil
  fail(push_text(result), reason)
end

local function push(repo, args, fields)
  local result = talk_to_server(repo, vim.list_extend({ "push", "--porcelain" }, args))
  if result.code ~= 0 then
    fail_to_push(result, fields.name)
  end
  fields.output = push_text(result)
  fields.up_to_date = result.stdout:find("[up to date]", 1, true) ~= nil
  return fields
end

local function push_tag(repo, args)
  local ref, remote = names.tag_ref(args.tag), args.remote or refs.remotes(repo)[1]
  if not remote then
    fail("This repository has no remote to push to.", "no_remote")
  end
  refs.existing(repo, ref)
  return push(repo, { names.plain(remote, "remote"), ref .. ":" .. ref }, { name = remote .. "/" .. args.tag })
end

local function lease(branch, expected)
  return ("--force-with-lease=refs/heads/%s:%s"):format(branch, expected)
end

function M.push(repo, args)
  if args.tag then
    return push_tag(repo, args)
  end
  local target = push_target.find(repo, args)
  if target.other_name then
    fail(("%s tracks %s, which has another name. Choose where to push."):format(target.branch, target.name), "other_name")
  end
  local options = target.sets_upstream and { "--set-upstream" } or {}
  if args.force then
    options[#options + 1] = lease(target.target, args.expected or "")
  end
  vim.list_extend(options, { target.remote, "refs/heads/" .. target.branch .. ":refs/heads/" .. target.target })
  return push(repo, options, { name = target.name, replaced = args.force and args.expected or nil })
end

function M.delete_remote_branch(repo, args)
  local remote, branch = names.split_remote(args.name, refs.remotes(repo))
  local options = { lease(branch, args.expected), names.plain(remote, "remote"), ":refs/heads/" .. branch }
  return push(repo, options, { name = args.name, hash = args.expected })
end

return M
