local fail = require("git.repo.task").fail
local process = require("git.repo.process")
local files = require("git.repo.files")
local messages = require("git.repo.messages")
local operation = require("git.repo.operation")
local conflicts = require("git.repo.conflicts")
local outcome = require("git.repo.outcome")
local M = {}

function M.mark_resolved(repo, args)
  process.must(process.act(repo, vim.list_extend({ "--literal-pathspecs", "add", "--all", "--" }, args.paths)))
  return {}
end

local function needs_a_choice(repo, file, edited)
  local both_changed = file.conflict == "UU" or file.conflict == "AA"
  local text = files.read(repo.root .. "/" .. file.path)
  return not both_changed or not edited[file.path] or not text or text:find("%z") ~= nil
end

local function sort_stopped_files(repo, included)
  local stopped, edited, open = conflicts.stopped_files(repo), conflicts.edited_paths(repo), {}
  local ready = vim.list_extend(vim.list_slice(stopped.resolved), included)
  for _, file in ipairs(stopped.conflicted) do
    table.insert(needs_a_choice(repo, file, edited) and open or ready, file.path)
  end
  for _, path in ipairs(ready) do
    open[#open + 1] = conflicts.has_markers(repo.root .. "/" .. path) and path or nil
  end
  return ready, open, stopped.others
end

function M.continue(repo, args)
  local current = operation.current(repo)
  if not current or current == "bisect" then
    fail("There is nothing to continue.", "changed")
  end
  local ready, open, others = sort_stopped_files(repo, args.included or {})
  local left_out = vim.iter(others):any(function(path)
    return not vim.tbl_contains(ready, path)
  end)
  if #open > 0 then
    fail("These files still have conflicts:" .. messages.indented(open), "unresolved", open)
  elseif current == "rebase" and left_out then
    fail("These files were changed too, but not staged. Git goes on only when they are part of the commit:"
      .. messages.indented(others), "unstaged", others)
  elseif #ready > 0 then
    M.mark_resolved(repo, { paths = ready })
  end
  local original = current == "rebase" and conflicts.original_head(repo, current) or nil
  local result = outcome.settled(repo, process.act(repo, { current, "--continue" }))
  result.previous = original
  return result
end

function M.abort(repo)
  local current = operation.current(repo)
  if not current then
    fail("There is nothing to abort.", "changed")
  end
  local resolved = conflicts.stopped_files(repo).resolved
  if #resolved > 0 then
    M.mark_resolved(repo, { paths = resolved })
  end
  process.must(process.act(repo, current == "bisect" and { "bisect", "reset" } or { current, "--abort" }))
  return {}
end

return M
