local task = require("git.repo.task")
local process = require("git.repo.process")
local parse = require("git.repo.parse")
local names = require("git.repo.names")
local refs = require("git.repo.refs")
local operation = require("git.repo.operation")
local overwrites = require("git.repo.overwrites")
local outcome = require("git.repo.outcome")
local objects = require("git.objects")
local fail = task.fail
local M = {}

function M.merge(repo, args)
  operation.refuse_unfinished(repo)
  local hash, ref = refs.resolve(repo, args.ref)
  overwrites.refuse_ignored(repo.root, overwrites.changed_paths(repo, "HEAD..." .. hash))
  local name = ref and names.short(ref) or hash
  local unambiguous = ref and process.line(process.run(repo.root, { "rev-parse", "--symbolic-full-name", name })) == ref
  return outcome.settled(repo, process.act(repo, { "merge", "--no-edit", unambiguous and name or ref or hash }))
end

function M.rebase(repo, args)
  operation.refuse_unfinished(repo)
  local hash, ref = refs.resolve(repo, args.onto)
  overwrites.refuse_ignored(repo.root, overwrites.changed_paths(repo, "HEAD", hash))
  return outcome.settled(repo, process.act(repo, { "rebase", ref or hash }))
end

local function ordered_commits(repo, hashes, newest_first)
  if #(hashes or {}) == 0 then
    fail("No commit was given.")
  end
  local wanted, resolved = {}, {}
  for index, hash in ipairs(hashes) do
    resolved[index] = refs.resolve(repo, hash)
    wanted[resolved[index]] = true
  end
  local args = { "rev-list", "--parents", #resolved == 1 and "--no-walk" or "--topo-order" }
  local commits = {}
  for line in process.read(repo, vim.list_extend(args, resolved)):gmatch("[^\n]+") do
    local ids = parse.words(line)
    if wanted[ids[1]] then
      table.insert(commits, newest_first and #commits + 1 or 1, { hash = ids[1], parent = ids[2], merge = #ids > 2 })
    end
    task.breathe()
  end
  return commits
end

local function was_empty(repo, text)
  local said = text:find("nothing to commit", 1, true) or text:find("nothing added to commit", 1, true)
    or text:find("no changes added to commit", 1, true)
  return said and not operation.current(repo)
end

local function replay_command(verb, commits)
  local merges = #vim.tbl_filter(function(commit)
    return commit.merge
  end, commits)
  if merges > 0 and merges < #commits then
    fail("Merge commits and ordinary commits cannot be taken together. Choose them separately.")
  end
  local args = { verb }
  vim.list_extend(args, merges > 0 and { "--mainline", "1" } or {})
  vim.list_extend(args, verb == "revert" and { "--no-edit" } or {})
  for _, commit in ipairs(commits) do
    args[#args + 1] = commit.hash
  end
  return args
end

local function replay(repo, verb, args)
  operation.refuse_unfinished(repo)
  local commits = ordered_commits(repo, args.hashes, verb == "revert")
  for _, commit in ipairs(commits) do
    local before, after = commit.parent or objects.empty_tree(commit.hash), commit.hash
    if verb == "revert" then
      before, after = after, before
    end
    overwrites.refuse_ignored(repo.root, overwrites.changed_paths(repo, before, after))
  end
  local result = process.act(repo, replay_command(verb, commits))
  if result.code ~= 0 and was_empty(repo, process.message_of(result)) then
    return { output = process.message_of(result), skipped = #commits }
  end
  return outcome.settled(repo, result)
end

function M.cherry_pick(repo, args)
  return replay(repo, "cherry-pick", args)
end

function M.revert(repo, args)
  return replay(repo, "revert", args)
end

function M.reset(repo, args)
  operation.refuse_during(repo)
  if not vim.tbl_contains({ "soft", "mixed", "hard" }, args.mode) then
    fail("Choose soft, mixed or hard.")
  end
  local target = refs.resolve(repo, args.target)
  process.must(process.act(repo, { "reset", "--" .. args.mode, "--no-recurse-submodules", target, "--" }))
  return { previous = refs.hash_of(repo, "ORIG_HEAD") }
end

return M
