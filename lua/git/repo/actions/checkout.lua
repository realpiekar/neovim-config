local task = require("git.repo.task")
local process = require("git.repo.process")
local names = require("git.repo.names")
local refs = require("git.repo.refs")
local worktrees = require("git.repo.worktrees")
local operation = require("git.repo.operation")
local outcome = require("git.repo.outcome")
local stash = require("git.repo.actions.stash")
local fail = task.fail
local M = {}

local function head_is(repo, ref, hash)
  local head = refs.head(repo)
  if ref then
    return head.ref == ref
  end
  return head.detached and head.hash == hash
end

function M.switch(repo, args, ref, hash)
  local before = head_is(repo, ref, hash)
  local result = process.act(repo, vim.list_extend({ "switch", "--no-overwrite-ignore" }, args))
  local text = process.message_of(result)
  if result.code ~= 0 and (before or not head_is(repo, ref, hash)) then
    fail(text, outcome.refusal_reason(text))
  end
  return { output = text, warning = result.code ~= 0 and text or nil, branch = ref and names.short(ref) }
end

local function switch_to_branch(repo, branch)
  if branch.worktree ~= repo.root then
    worktrees.refuse_checked_out(branch)
  end
  return M.switch(repo, { "--no-guess", branch.name }, branch.ref)
end

local function checkout_remote(repo, args, ref)
  local _, remote_branch = names.split_remote(names.short(ref), refs.remotes(repo))
  local name = args.name or remote_branch
  local branch_ref = names.branch_ref(name)
  if not refs.hash_of(repo, branch_ref) then
    return M.switch(repo, { "--track", "--create", names.valid(name), ref }, branch_ref)
  end
  local branch = refs.branch(repo, name)
  if branch.upstream ~= ref then
    fail("There is already a local branch called " .. name .. ".", "exists")
  end
  return switch_to_branch(repo, branch)
end

function M.checkout(repo, args)
  local hash, ref = refs.resolve(repo, args.ref)
  if ref and vim.startswith(ref, "refs/remotes/") then
    return checkout_remote(repo, args, ref)
  elseif ref and vim.startswith(ref, "refs/heads/") then
    return switch_to_branch(repo, refs.branch(repo, names.short(ref)))
  end
  return M.switch(repo, { "--detach", hash }, nil, hash)
end

function M.smart_checkout(repo, args)
  operation.refuse_unfinished(repo)
  local from = refs.head(repo)
  local target = names.short(names.plain(args.ref, "revision"))
  local label = ("Smart Checkout from %s to %s"):format(from.branch or from.hash:sub(1, 8), target)
  local saved = stash.put_aside(repo, label)
  local ok, result = pcall(M.checkout, repo, args)
  if saved then
    local restored, back = pcall(stash.put_back, repo, saved)
    if not restored then
      local text = "Your changes are safe in the stash \"" .. label .. "\", but they could not be put back:\n"
        .. task.described(back).message
      fail(ok and text or task.described(result).message .. "\n" .. text, "stash_kept")
    end
    if ok then
      result.conflicts, result.stash = back.conflicts, back.stash
    end
  end
  if not ok then
    error(result, 0)
  end
  return result
end

return M
