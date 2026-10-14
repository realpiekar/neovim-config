local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local parse = require("git.repo.parse")
local names = require("git.repo.names")
local stashes = require("git.repo.stashes")
local M = {}

local config_command = { "config", "-z", "--list" }
local head_ref_command = { "symbolic-ref", "--quiet", "HEAD" }
local head_hash_command = { "rev-parse", "--quiet", "--verify", "HEAD^{commit}" }
local branch_fields = {
  "%(refname)", "%(objectname)", "%(upstream)", "%(upstream:remotename)", "%(upstream:remoteref)", "%(worktreepath)",
}

M.plain_command = { "for-each-ref", "--format=" .. parse.plain_ref_format, "refs/heads", "refs/remotes" }

function M.config(repo)
  return parse.config(process.read(repo, config_command))
end

local function head_from(ref_result, hash_result)
  local ref = process.line(ref_result)
  return { ref = ref, branch = ref and names.short(ref), hash = process.line(hash_result), detached = not ref }
end

function M.head(repo)
  return head_from(unpack(process.gather({
    process.command(repo.root, head_ref_command), process.command(repo.root, head_hash_command),
  })))
end

function M.with_facts(repo, ...)
  local jobs = {}
  for i, args in ipairs({ config_command, head_ref_command, head_hash_command, ... }) do
    jobs[i] = process.command(repo.root, args)
  end
  local results = process.gather(jobs)
  return parse.config(process.output(results[1])), head_from(results[2], results[3]), unpack(results, 4)
end

function M.remote_names(config)
  local remotes = {}
  for key in pairs(config) do
    remotes[#remotes + 1] = key:match("^remote%.(.+)%.url$")
  end
  table.sort(remotes, function(a, b)
    if (a == "origin") ~= (b == "origin") then
      return a == "origin"
    end
    return a < b
  end)
  return remotes
end

function M.remotes(repo)
  return M.remote_names(M.config(repo))
end

function M.hash_of(repo, revision)
  local hash = process.line(process.run(repo.root, { "rev-parse", "--quiet", "--verify", revision .. "^{commit}" }))
  return hash ~= "" and hash or nil
end

function M.existing(repo, ref)
  local hash = M.hash_of(repo, ref)
  if not hash then
    fail(names.short(ref) .. " does not exist any more.", "changed")
  end
  return hash
end

local function is_full(revision)
  return revision == "HEAD" or vim.startswith(revision, "refs/") or #revision >= 40 and not revision:find("%X")
end

function M.resolve(repo, revision)
  names.plain(revision, "revision")
  local prefixes = is_full(revision) and { "" } or { "refs/heads/", "refs/remotes/", "refs/tags/", "" }
  local jobs = {}
  for i, prefix in ipairs(prefixes) do
    jobs[i] = process.command(repo.root, { "rev-parse", "--quiet", "--verify", prefix .. revision .. "^{commit}" })
  end
  for i, result in ipairs(process.gather(jobs)) do
    local hash, name = process.line(result), prefixes[i] .. revision
    if hash then
      return hash, vim.startswith(name, "refs/") and name or nil
    elseif result.code == 127 then
      fail(process.message_of(result))
    end
  end
  fail("There is no commit called " .. names.short(revision) .. ".", "changed")
end

function M.worktree_path(repo, path)
  return path == repo.common_dir and repo.main_root or path
end

function M.branch(repo, name)
  local ref = names.branch_ref(name)
  local listing = process.read(repo, { "for-each-ref", "--format=" .. table.concat(branch_fields, "%00") .. "%00", ref })
  local found
  parse.records(listing, #branch_fields, function(record)
    local listed_ref, hash, upstream, remote, remote_ref, path = unpack(record)
    if listed_ref == ref then
      found = {
        name = name, ref = ref, hash = hash, upstream = upstream ~= "" and upstream or nil,
        remote = remote ~= "" and remote or nil, remote_ref = remote_ref ~= "" and remote_ref or nil,
        worktree = path ~= "" and M.worktree_path(repo, path) or nil,
      }
    end
  end)
  if not found then
    fail("The branch " .. name .. " does not exist.", "changed")
  end
  return found
end

local function find_main(known, remote_heads, config, current)
  for _, remote in ipairs(M.remote_names(config)) do
    local target = remote_heads["refs/remotes/" .. remote .. "/HEAD"]
    local branch = target and names.without(target, "refs/remotes/" .. remote .. "/")
    if branch then
      return known["refs/heads/" .. branch] and "refs/heads/" .. branch or target
    end
  end
  local usual_names = { config["init.defaultbranch"] or "main", "main", "master", "trunk", "develop" }
  for _, prefix in ipairs({ "refs/heads/", "refs/remotes/origin/" }) do
    for _, name in ipairs(usual_names) do
      if known[prefix .. name] then
        return prefix .. name
      end
    end
  end
  return current
end

function M.main_commit(listing, config, head)
  local hashes, remote_heads = parse.plain_refs(listing)
  local ref = find_main(hashes, remote_heads, config, head.ref)
  return ref, hashes[ref]
end

local function set_of_refs(...)
  local set = {}
  for _, entries in ipairs({ ... }) do
    for _, entry in ipairs(entries) do
      set[entry.ref] = true
    end
  end
  return set
end

local function leading(entries, ...)
  local rank = {}
  for i, name in pairs({ ... }) do
    rank[name] = math.min(rank[name] or i, i)
  end
  local first, rest = {}, {}
  for _, entry in ipairs(entries) do
    table.insert(rank[entry.name] and first or rest, entry)
  end
  table.sort(first, function(a, b)
    return rank[a.name] < rank[b.name]
  end)
  return vim.list_extend(first, rest)
end

function M.read(repo)
  local config, head, listing, stash_listing = M.with_facts(repo, {
    "for-each-ref", "--sort=-creatordate", "--format=" .. parse.ref_format, "refs/heads", "refs/remotes", "refs/tags",
  }, stashes.list_command)
  local found, remotes = parse.refs(process.output(listing)), M.remote_names(config)
  for _, branch in ipairs(found.locals) do
    branch.worktree = branch.worktree and M.worktree_path(repo, branch.worktree)
  end
  for _, branch in ipairs(found.remotes) do
    branch.remote, branch.branch = names.split_remote(branch.name, remotes)
  end
  local main_ref = find_main(set_of_refs(found.locals, found.remotes), found.remote_heads, config, head.ref)
  local main = main_ref and names.short(main_ref)
  return {
    head = head,
    main = main,
    main_ref = main_ref,
    locals = leading(found.locals, head.branch or main, main),
    remotes = leading(found.remotes, main and "origin/" .. main, main),
    tags = found.tags,
    stashes = parse.stashes(repo.bare and "" or process.output(stash_listing)),
    remote_names = remotes,
  }
end

return M
