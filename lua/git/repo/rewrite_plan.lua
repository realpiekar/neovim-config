local task = require("git.repo.task")
local process = require("git.repo.process")
local parse = require("git.repo.parse")
local names = require("git.repo.names")
local refs = require("git.repo.refs")
local worktrees = require("git.repo.worktrees")
local operation = require("git.repo.operation")
local fail = task.fail
local M = {}

local history_format = "--format=%H%x00%P%x00%T%x00%an%x00%ae%x00%ad%x00%B"

local function set_of(list)
  local set = {}
  for _, item in ipairs(list) do
    set[item] = true
  end
  return set
end

local function split_by_head(repo, head, hashes)
  local own, others = {}, {}
  local args = vim.list_extend(vim.list_extend({ "rev-list" }, hashes), { "--not", head.hash, "--" })
  local outside = set_of(vim.split(process.read(repo, args), "\n"))
  for _, hash in ipairs(hashes) do
    table.insert(outside[hash] and others or own, hash)
  end
  return own, others
end

local function chosen_branch(repo, args)
  local hashes, head = {}, refs.head(repo)
  for index, hash in ipairs(args.hashes) do
    hashes[index] = names.plain(hash, "commit")
  end
  if args.into_parent then
    hashes[2] = refs.hash_of(repo, hashes[1] .. "^") or fail("This is the first commit, there is nothing before it.")
  end
  local ref, few = nil, #hashes == 1 and 1 or 2
  if head.ref and head.hash then
    local own, others = split_by_head(repo, head, hashes)
    if #own == #hashes or #own >= few then
      ref, hashes = head.ref, own
    elseif #others >= few then
      hashes = others
    end
  end
  return ref, hashes
end

local function chain_of(repo, hashes)
  local parents, child_of = {}, {}
  local listing = process.read(repo, vim.list_extend({ "rev-list", "--no-walk=unsorted", "--parents" }, hashes))
  for line in listing:gmatch("[^\n]+") do
    local ids = parse.words(line)
    parents[ids[1]] = vim.list_slice(ids, 2)
  end
  for hash, list in pairs(parents) do
    child_of[list[1] or ""] = hash
  end
  local hash = vim.iter(hashes):find(function(id)
    return not child_of[id]
  end)
  local chain = {}
  while parents[hash] do
    chain[#chain + 1] = hash
    hash = #parents[hash] == 1 and parents[hash][1] or nil
  end
  if #chain < vim.tbl_count(parents) then
    fail("These commits do not follow each other on one branch, or there is a merge among them.\n"
      .. "Select commits that are next to each other in the graph.")
  end
  return chain, parents[chain[#chain]]
end

local function branch_holding(repo, hash)
  local listing = process.read(repo, { "for-each-ref", "--format=%(refname)", "--contains=" .. hash, "refs/heads/" })
  local holding = vim.split(listing, "\n", { trimempty = true })
  if #holding == 0 then
    fail("No local branch has these commits. Create a branch there first.")
  elseif #holding > 1 then
    fail("Several branches have these commits: " .. table.concat(vim.tbl_map(names.short, holding), ", ")
      .. ".\nCheck out the one you want to change.")
  end
  return holding[1]
end

function M.refuse_busy_branch(repo, ref)
  local name = names.short(ref)
  for _, tree in ipairs(worktrees.list(repo)) do
    if tree.operation and (tree.ref == ref or tree.operation_branch == name) then
      local title = operation.titles[tree.operation]
      fail(("%s of %s is in progress in %s. Continue or abort it first."):format(title, name, tree.path), "operation")
    end
  end
end

local function refuse_cut_history(repo, oldest, parents)
  if #parents == 0 and process.line(process.run(repo.root, { "rev-parse", "--is-shallow-repository" })) == "true" then
    fail("The history before " .. oldest:sub(1, 8) .. " was not downloaded, so this commit cannot be changed.")
  end
end

local function read_history(repo, tip, excluded)
  local history, by_hash = {}, {}
  local args = { "log", "-z", "--topo-order", "--reverse", "--date=raw", history_format, tip, "--not" }
  vim.list_extend(vim.list_extend(args, excluded), { "--" })
  parse.records(process.read(repo, args), 7, function(record)
    local commit = {
      hash = record[1], parents = parse.words(record[2]), tree = record[3], author = record[4], email = record[5],
      date = record[6], message = record[7],
    }
    history[#history + 1], by_hash[commit.hash] = commit, commit
  end)
  return history, by_hash
end

local function followers_of(chain, history)
  local joined, moved, list = set_of(chain), { [chain[1]] = true }, {}
  for _, commit in ipairs(history) do
    for _, parent in ipairs(joined[commit.hash] and {} or commit.parents) do
      if joined[parent] and parent ~= chain[1] then
        fail("Another line of commits starts at " .. parent:sub(1, 8) .. " and is merged later, so it cannot be squashed.")
      elseif moved[parent] and not moved[commit.hash] then
        moved[commit.hash], list[#list + 1] = true, commit
      end
    end
    task.breathe()
  end
  return list
end

function M.make(repo, args)
  local ref, hashes = args.branch and names.branch_ref(args.branch), args.hashes
  if not ref then
    ref, hashes = chosen_branch(repo, args)
  end
  local chain, excluded = chain_of(repo, hashes)
  ref = ref or branch_holding(repo, chain[1])
  M.refuse_busy_branch(repo, ref)
  refuse_cut_history(repo, chain[#chain], excluded)
  local tip = refs.existing(repo, ref)
  local history, by_hash = read_history(repo, tip, excluded)
  local plan = { ref = ref, tip = tip, chain = {}, excluded = excluded, followers = followers_of(chain, history) }
  for index, hash in ipairs(chain) do
    plan.chain[index] = by_hash[hash] or fail(names.short(ref) .. " does not have these commits any more.", "changed")
  end
  return plan
end

return M
