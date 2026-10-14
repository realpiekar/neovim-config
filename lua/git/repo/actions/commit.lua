local uv = vim.uv
local task = require("git.repo.task")
local process = require("git.repo.process")
local parse = require("git.repo.parse")
local names = require("git.repo.names")
local files = require("git.repo.files")
local messages = require("git.repo.messages")
local refs = require("git.repo.refs")
local worktrees = require("git.repo.worktrees")
local operation = require("git.repo.operation")
local fail = task.fail
local M = {}

local paths_per_command = 500
local index_attempts = 15
local index_pause = 200

local function zero_ended(paths)
  return table.concat(paths, "\0") .. "\0"
end

local function commit_place(repo, args)
  local tree = worktrees.find(repo, args.path)
  if tree.missing then
    fail("This folder is gone: " .. tree.path, "changed")
  elseif tree.branch ~= args.branch then
    fail(("%s is on %s now."):format(vim.fs.basename(tree.path), tree.branch or "no branch"), "changed")
  end
  local place = { root = tree.path, git_dir = tree.git_dir }
  operation.refuse_unfinished(place)
  return place, tree.hash
end

local function sort_out(place, args)
  local dropped, staged, whole = {}, {}, {}
  for _, file in ipairs(args.files) do
    local only_in_index = file.status == "D" and file.staged and not file.modified
      and files.exists(place.root .. "/" .. file.path)
    local list = only_in_index and dropped or args.staged_only and file.staged and file.modified and staged or whole
    list[#list + 1] = file.path
    if file.old_path and file.status ~= "C" then
      dropped[#dropped + 1] = file.old_path
    end
  end
  return dropped, staged, whole
end

local function staged_entries(place, paths)
  local entries = {}
  for first = 1, #paths, paths_per_command do
    local last = math.min(first + paths_per_command - 1, #paths)
    entries[#entries + 1] = process.read(place, vim.list_extend({ "ls-files", "-z", "--stage", "--" }, paths, first, last))
  end
  return table.concat(entries)
end

local function copy_index(place, index)
  local real = place.git_dir .. "/index"
  if files.exists(real) then
    local copied, problem = uv.fs_copyfile(real, index)
    if not copied then
      fail("The index could not be copied: " .. problem)
    end
  end
end

local function prepare_index(place, args, index, before)
  local env = { GIT_INDEX_FILE = index }
  local function update(options, input)
    if input ~= "" and input ~= "\0" then
      process.must(process.act(place, vim.list_extend({ "update-index", "-z" }, options), { env = env, input = input }))
    end
  end
  copy_index(place, index)
  local start = before and { "read-tree", "-m", "-i", "HEAD" } or { "read-tree", "--empty" }
  process.must(process.act(place, start, { env = env }))
  local dropped, staged, whole = sort_out(place, args)
  update({ "--force-remove", "--stdin" }, zero_ended(dropped))
  update({ "--index-info" }, staged_entries(place, staged))
  update({ "--add", "--remove", "--replace", "--stdin" }, zero_ended(whole))
  if before and not args.amend
    and process.act(place, { "diff-index", "--cached", "--quiet", "HEAD", "--" }, { env = env }).code == 0 then
    fail("There is nothing to commit, these files are the same as in the last commit.", "changed")
  end
  return env
end

local function match_index_to_head(place, paths)
  if #paths == 0 then
    return
  end
  local result
  for attempt = 1, index_attempts do
    result = process.act(place, { "reset", "--quiet", "--pathspec-from-file=-", "--pathspec-file-nul" }, {
      env = { GIT_LITERAL_PATHSPECS = "1" }, input = zero_ended(paths),
    })
    if result.code == 0 then
      return
    elseif attempt < index_attempts then
      task.pause(index_pause)
    end
  end
  return "The index could not be updated, so these files may look staged. \"git reset\" repairs it.\n"
    .. process.message_of(result)
end

local function touched_paths(place, args, before, after)
  local paths = {}
  for _, file in ipairs(args.files) do
    paths[#paths + 1] = file.path
    paths[#paths + 1] = file.old_path
  end
  local listing = before and { "diff-tree", "-r", "-z", "--name-only", "--no-renames", before, after }
    or { "ls-tree", "-r", "-z", "--name-only", after }
  for path in parse.tokens(process.read(place, listing)) do
    paths[#paths + 1] = path
  end
  return paths
end

function M.create(repo, args)
  local message = messages.tidy(args.message)
  if message == "" then
    fail("The message is empty.")
  elseif #args.files == 0 and not args.amend then
    fail("No files are chosen.")
  end
  local place, before = commit_place(repo, args)
  local index = ("%s/nvim-commit-%d"):format(place.git_dir, uv.os_getpid())
  local ok, result = pcall(function()
    local env = prepare_index(place, args, index, before)
    return process.act(place, { "commit", "--quiet", "--cleanup=whitespace", "--file=-", args.amend and "--amend" or nil }, {
      env = env, input = message .. "\n",
    })
  end)
  uv.fs_unlink(index)
  uv.fs_unlink(index .. ".lock")
  if not ok then
    error(result, 0)
  end
  local after = refs.hash_of(place, "HEAD")
  if after == before then
    process.must(result)
    return args.amend and { unchanged = true, commit = after, before = before }
      or fail("Git made no commit.\n" .. process.message_of(result))
  end
  local index_problem = match_index_to_head(place, touched_paths(place, args, before, after))
  return {
    commit = after, before = before, warning = index_problem or result.code ~= 0 and process.message_of(result) or nil,
  }
end

function M.undo(repo, args)
  local place = commit_place(repo, args)
  local command = args.target
    and { "update-ref", "-m", "undo: back to " .. args.target, "HEAD", names.plain(args.target, "commit"), args.expected }
    or { "update-ref", "-d", "HEAD", args.expected }
  if process.act(place, command).code ~= 0 then
    fail((args.branch or "HEAD") .. " moved at the same moment. Nothing was changed.", "changed")
  end
  return { warning = match_index_to_head(place, args.unstaged) }
end

return M
