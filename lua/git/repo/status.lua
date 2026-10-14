local process = require("git.repo.process")
local parse = require("git.repo.parse")
local refs = require("git.repo.refs")
local M = {}

function M.command(...)
  return { "status", "--porcelain=v2", "-z", "--untracked-files=all", ... }
end

function M.files(repo)
  return parse.status(process.read(repo, M.command()))
end

function M.unmerged_files(repo)
  return vim.tbl_filter(function(file)
    return file.conflict ~= nil
  end, M.files(repo))
end

function M.ignored_paths(root)
  local paths = {}
  for _, file in ipairs(parse.status(process.output(process.run(root, M.command("--ignored=matching"))))) do
    if file.ignored then
      paths[#paths + 1] = file.path
    end
  end
  return paths
end

function M.changes(root)
  local born = refs.hash_of({ root = root }, "HEAD")
  local results = process.gather({
    process.command(root, M.command()),
    process.command(root, { "diff", "-z", "--numstat", "--find-renames", born and "HEAD" or "--cached", "--" }),
  })
  local files = parse.status(process.output(results[1]))
  parse.line_counts(process.output(results[2]), files)
  return files
end

function M.count(files)
  local changes = { staged = 0, modified = 0, untracked = 0, conflicts = 0, total = #files }
  for _, file in ipairs(files) do
    changes.staged = changes.staged + (file.staged and 1 or 0)
    changes.modified = changes.modified + (file.modified and 1 or 0)
    changes.untracked = changes.untracked + (file.untracked and 1 or 0)
    changes.conflicts = changes.conflicts + (file.conflict and 1 or 0)
  end
  return changes
end

return M
