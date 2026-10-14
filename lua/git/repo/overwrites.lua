local uv = vim.uv
local task = require("git.repo.task")
local process = require("git.repo.process")
local parse = require("git.repo.parse")
local files = require("git.repo.files")
local messages = require("git.repo.messages")
local M = {}

local paths_per_command = 500

function M.changed_paths(repo, ...)
  local paths = {}
  local result = process.run(repo.root, { "diff", "-z", "--name-only", "--no-renames", "--diff-filter=d", ... })
  for path in parse.tokens(result.stdout) do
    paths[#paths + 1] = path
  end
  return paths
end

local function blocker_of(root, path)
  if files.exists(root .. "/" .. path) then
    return path
  end
  local parent = path:match("^(.*)/")
  while parent do
    local stat = uv.fs_lstat(root .. "/" .. parent)
    if stat then
      return stat.type ~= "directory" and parent or nil
    end
    parent = parent:match("^(.*)/")
  end
end

function M.untracked(root, paths, ...)
  local blockers, seen, found = {}, {}, {}
  for _, path in ipairs(paths) do
    local blocker = blocker_of(root, path)
    if blocker and not seen[blocker] then
      seen[blocker] = true
      blockers[#blockers + 1] = blocker
    end
    task.breathe()
  end
  for first = 1, #blockers, paths_per_command do
    local args = vim.list_extend({ "ls-files", "-z", "--others", ... }, { "--" })
    vim.list_extend(args, blockers, first, math.min(first + paths_per_command - 1, #blockers))
    for path in parse.tokens(process.output(process.run(root, args))) do
      found[#found + 1] = path
    end
  end
  return found
end

function M.refuse_ignored(root, paths)
  local ignored = M.untracked(root, paths, "--ignored", "--exclude-standard")
  if #ignored > 0 then
    task.fail("These files are ignored by Git and would be overwritten. Move them away first:"
      .. messages.indented(ignored), "untracked_files")
  end
end

return M
