local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local names = require("git.repo.names")
local files = require("git.repo.files")
local messages = require("git.repo.messages")
local stashes = require("git.repo.stashes")
local operation = require("git.repo.operation")
local overwrites = require("git.repo.overwrites")
local outcome = require("git.repo.outcome")
local M = {}

local function refuse_existing_files(repo, stash)
  local found = {}
  for _, file in ipairs(stash.files) do
    if file.untracked and files.exists(repo.root .. "/" .. file.path) then
      found[#found + 1] = file.path
    end
  end
  if #found > 0 then
    fail("The stash brings back untracked files that already exist here. Move them away first:"
      .. messages.indented(found), "untracked_files")
  end
end

local function apply(repo, hash)
  local stash = stashes.show(repo, hash)
  refuse_existing_files(repo, stash)
  overwrites.refuse_ignored(repo.root, overwrites.changed_paths(repo, stash.parents[1], hash))
  local result = process.act(repo, { "stash", "apply", "--index", hash })
  if result.code ~= 0 and result.stderr:find("without --index", 1, true) then
    result = process.act(repo, { "stash", "apply", hash })
  end
  return outcome.settled(repo, result)
end

local function drop(repo, hash)
  for _, stash in ipairs(stashes.list(repo)) do
    if stash.hash == hash then
      local result = process.must(process.act(repo, { "stash", "drop", stash.name }))
      local dropped = result.stdout:match("%((%x+)%)")
      if dropped ~= hash then
        local message = process.line(process.run(repo.root, { "log", "-1", "--format=%s", dropped }))
        process.act(repo, { "stash", "store", "--message", message, dropped })
        fail("The list of stashes changed at the same moment. Nothing was dropped.", "changed")
      end
      return
    end
  end
  fail("This stash is gone already.", "changed")
end

function M.put_aside(repo, label)
  local known = {}
  for _, stash in ipairs(stashes.list(repo)) do
    known[stash.hash] = true
  end
  process.must(process.act(repo, { "stash", "push", "--message", label }))
  for _, stash in ipairs(stashes.list(repo)) do
    if not known[stash.hash] and stash.message == label then
      return stash.hash
    end
  end
end

function M.put_back(repo, hash)
  local result = apply(repo, hash)
  if result.conflicts then
    result.stash = hash
  else
    drop(repo, hash)
  end
  return result
end

function M.push(repo, args)
  operation.refuse_unfinished(repo)
  local options = { "stash", "push", args.untracked and "--include-untracked" or "--no-include-untracked" }
  if args.message and args.message ~= "" then
    vim.list_extend(options, { "--message", args.message })
  end
  local before = stashes.list(repo)[1]
  local result = process.must(process.act(repo, options))
  local after = stashes.list(repo)[1]
  local is_new = after and (not before or after.hash ~= before.hash)
  return { output = process.message_of(result), hash = is_new and after.hash or nil }
end

function M.apply(repo, args)
  operation.refuse_unfinished(repo)
  return apply(repo, names.plain(args.hash, "stash"))
end

function M.pop(repo, args)
  operation.refuse_unfinished(repo)
  return M.put_back(repo, names.plain(args.hash, "stash"))
end

function M.drop(repo, args)
  drop(repo, names.plain(args.hash, "stash"))
  return { hash = args.hash }
end

return M
