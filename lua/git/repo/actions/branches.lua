local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local parse = require("git.repo.parse")
local names = require("git.repo.names")
local refs = require("git.repo.refs")
local worktrees = require("git.repo.worktrees")
local checkout = require("git.repo.actions.checkout")
local M = {}

function M.start_point(repo, name, start)
  names.valid(name)
  local hash, ref = refs.resolve(repo, start or "HEAD")
  if refs.hash_of(repo, names.branch_ref(name)) then
    fail("There is already a branch called " .. name .. ".", "exists")
  end
  local remote_name = ref and names.without(ref, "refs/remotes/")
  if remote_name then
    local _, remote_branch = names.split_remote(remote_name, refs.remotes(repo))
    if remote_branch == name then
      return "--track", ref
    end
  end
  return "--no-track", hash
end

local function branch_settings(repo, name)
  local prefix, settings = "branch." .. name .. ".", {}
  for entry in parse.tokens(process.read(repo, { "config", "--local", "-z", "--list" })) do
    local key, value = entry:match("^([^\n]*)\n(.*)$")
    if key and vim.startswith(key, prefix) and not key:find(".", #prefix + 1, true) then
      settings[#settings + 1] = { key, value }
    end
  end
  return settings
end

local function restore_settings(repo, settings)
  for _, setting in ipairs(settings) do
    process.must(process.act(repo, { "config", "--local", "--add", unpack(setting) }))
  end
end

function M.create(repo, args)
  local name = args.name
  local track, from = M.start_point(repo, name, args.start)
  if args.checkout then
    return checkout.switch(repo, { track, "--create", name, from }, names.branch_ref(name))
  end
  local result = process.must(process.act(repo, { "branch", track, name, from }))
  restore_settings(repo, args.settings or {})
  return { output = process.message_of(result), branch = name }
end

function M.rename(repo, args)
  local name = names.plain(args.name, "branch")
  refs.existing(repo, names.branch_ref(name))
  process.must(process.act(repo, { "branch", "--move", name, names.valid(args.new_name) }))
  return { branch = args.new_name }
end

function M.delete(repo, args)
  local branch = refs.branch(repo, args.name)
  worktrees.refuse_checked_out(branch)
  local settings = branch_settings(repo, branch.name)
  local result = process.must(process.act(repo, { "-c", "core.abbrev=no", "branch", "-D", branch.name }))
  local deleted = result.stdout:match("%(was (%x+)%)") or branch.hash
  if deleted ~= args.expected then
    process.act(repo, { "branch", "--no-track", branch.name, deleted })
    restore_settings(repo, settings)
    fail(branch.name .. " moved at the same moment. It was not deleted.", "changed")
  end
  return { hash = deleted, settings = settings }
end

return M
