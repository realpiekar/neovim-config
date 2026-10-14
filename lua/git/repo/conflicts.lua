local uv = vim.uv
local process = require("git.repo.process")
local parse = require("git.repo.parse")
local files = require("git.repo.files")
local refs = require("git.repo.refs")
local status = require("git.repo.status")
local M = {}

function M.edited_paths(repo)
  local stopped_at = process.line(process.run(repo.root, { "rev-parse", "--quiet", "--verify", "AUTO_MERGE^{tree}" }))
  local index_copy, edited = vim.fn.tempname(), {}
  uv.fs_copyfile(repo.git_dir .. "/index", index_copy)
  local result = process.run(repo.root, {
    "-c", "diff.autoRefreshIndex=true", "diff", "-z", "--name-only", "--no-renames", "--diff-filter=d", stopped_at,
  }, { env = { GIT_INDEX_FILE = index_copy } })
  uv.fs_unlink(index_copy)
  for path in parse.tokens(process.output(result)) do
    edited[path] = true
  end
  return edited
end

function M.edited_since_stop(repo, operation)
  local edited = M.edited_paths(repo)
  return vim.tbl_filter(function(file)
    local thrown_away = operation == "rebase" or operation == "am" or file.staged or file.conflict
    return edited[file.path] and thrown_away and not file.untracked
  end, status.changes(repo.root))
end

function M.original_head(repo, operation)
  local path = operation == "rebase" and "/rebase-merge/orig-head" or "/sequencer/head"
  return refs.hash_of(repo, files.read(repo.git_dir .. path) or "")
end

function M.has_markers(path)
  local text = "\n" .. (files.read(path) or "")
  return text:find("\n<<<<<<< ", 1, true) ~= nil or text:find("\n>>>>>>> ", 1, true) ~= nil
end

local function resolved_before(repo)
  local paths = {}
  for entry in parse.tokens(process.read(repo, { "ls-files", "-z", "--resolve-undo" })) do
    paths[entry:match("\t(.*)$")] = true
  end
  return paths
end

function M.stopped_files(repo)
  local found, resolved_once = { conflicted = {}, resolved = {}, others = {} }, resolved_before(repo)
  for _, file in ipairs(status.files(repo)) do
    if file.conflict then
      table.insert(found.conflicted, file)
    elseif file.modified and not file.submodule then
      table.insert(resolved_once[file.path] and found.resolved or found.others, file.path)
    end
  end
  return found
end

return M
