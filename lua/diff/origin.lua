local git_changes = require("git.changes")
local M = {}

function M.from_git(repo)
  return {
    folder = repo.toplevel, id = repo.gitdir, repo = repo,
    read = function(revision, path)
      return git_changes.show(repo, revision, path)
    end,
  }
end

function M.from_texts(folder, name, read)
  return { folder = folder, id = name, read = read }
end

return M
