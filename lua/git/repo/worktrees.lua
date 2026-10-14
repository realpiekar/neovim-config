local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local parse = require("git.repo.parse")
local files = require("git.repo.files")
local git_dir = require("git.git_dir")
local refs = require("git.repo.refs")
local status = require("git.repo.status")
local operation = require("git.repo.operation")
local M = {}

local function list_command()
  return { "worktree", "list", "--porcelain", process.at_least(2, 36) and "-z" or nil }
end

local function from_listing(repo, text)
  local trees = parse.worktrees(text, process.at_least(2, 36) and "\0" or "\n")
  for _, tree in ipairs(trees) do
    tree.path = refs.worktree_path(repo, tree.path)
    tree.name, tree.current = vim.fs.basename(tree.path), tree.path == repo.root
    tree.missing = not tree.bare and not files.exists(tree.path .. "/.git") and not (tree.main and files.exists(tree.path))
    if not tree.missing then
      tree.git_dir = tree.main and repo.common_dir or git_dir.of(tree.path)
      tree.operation, tree.operation_branch = git_dir.operation(tree.git_dir)
    end
  end
  return trees
end

function M.list(repo)
  return from_listing(repo, process.read(repo, list_command()))
end

function M.quick_overview(repo)
  local trees = M.list(repo)
  for _, tree in ipairs(trees) do
    if tree.current then
      tree.operation = operation.current(repo)
      tree.changes = tree.operation and status.count(status.files(repo)) or nil
    end
  end
  return trees
end

function M.find(repo, path)
  for _, tree in ipairs(M.list(repo)) do
    if tree.path == path then
      return tree
    end
  end
  fail("There is no worktree in " .. tostring(path) .. ".", "changed")
end

function M.refuse_checked_out(branch)
  if branch.worktree then
    fail(branch.name .. " is checked out in " .. branch.worktree .. ".", "other_worktree")
  end
end

local function ask_for_distances(ask, repo, trees, base)
  local distances, asked, asked_refs = { [base] = { 0, 0 } }, { [base] = true }, {}
  for _, tree in ipairs(trees) do
    if tree.hash and not asked[tree.hash] then
      asked[tree.hash] = true
      if tree.ref and process.at_least(2, 41) then
        asked_refs[#asked_refs + 1] = tree.ref
      else
        ask(repo.root, { "rev-list", "--left-right", "--count", base .. "..." .. tree.hash }, function(result)
          distances[tree.hash] = { parse.distance(result.stdout) }
        end)
      end
    end
  end
  if #asked_refs > 0 then
    local format = "--format=%(objectname) %(ahead-behind:" .. base .. ")"
    ask(repo.root, vim.list_extend({ "for-each-ref", format }, asked_refs), function(result)
      for hash, ahead, behind in result.stdout:gmatch("(%x+) (%d+) (%d+)") do
        distances[hash] = { tonumber(ahead), tonumber(behind) }
      end
    end)
  end
  return distances
end

local function ask_for_changes(ask, tree)
  ask(tree.path, status.command(), function(result)
    if result.code == 0 then
      tree.changes = status.count(parse.status(result.stdout))
    else
      tree.problem = process.message_of(result)
    end
  end)
end

local function ask_for_hidden_pick(ask, tree)
  ask(tree.path, operation.picks_command, function(result)
    tree.operation = operation.hidden_pick(result)
  end)
end

function M.overview(repo)
  local config, head, listing, ref_listing = refs.with_facts(repo, list_command(), refs.plain_command)
  local trees = from_listing(repo, process.output(listing))
  local main_ref, base = refs.main_commit(process.output(ref_listing), config, head)
  local jobs, answers = {}, {}
  local function ask(cwd, args, answer)
    jobs[#jobs + 1], answers[#answers + 1] = process.command(cwd, args), answer
  end
  local distances = base and ask_for_distances(ask, repo, trees, base) or {}
  local present = vim.tbl_filter(function(tree)
    return not tree.missing and not tree.bare
  end, trees)
  for _, tree in ipairs(present) do
    ask_for_changes(ask, tree)
  end
  for _, tree in ipairs(present) do
    if operation.hides_picks(tree.git_dir) then
      ask_for_hidden_pick(ask, tree)
    end
  end
  for i, result in ipairs(process.gather(jobs)) do
    answers[i](result)
  end
  for _, tree in ipairs(trees) do
    tree.ahead, tree.behind = unpack(distances[tree.hash] or {})
    tree.merged = tree.ahead == 0 and tree.ref ~= main_ref
  end
  return trees
end

function M.signature(repo)
  local results = process.gather({
    process.command(repo.root, { "for-each-ref", "--format=%(objectname) %(refname) %(symref)" }),
    process.command(repo.root, list_command()),
  })
  local parts = { process.output(results[1]), process.output(results[2]) }
  for _, tree in ipairs(from_listing(repo, results[2].stdout)) do
    parts[#parts + 1] = tree.missing and "missing"
      or (tree.operation or "none") .. files.stamp(tree.git_dir .. "/reftable/tables.list")
  end
  parts[#parts + 1] = files.stamp(repo.common_dir .. "/config")
  parts[#parts + 1] = files.stamp(repo.common_dir .. "/logs/refs/stash")
  return vim.fn.sha256(table.concat(parts, "\n")):sub(1, 16)
end

return M
