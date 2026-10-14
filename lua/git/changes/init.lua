local content = require("git.changes.content")
local index = require("git.changes.index")
local listing = require("git.changes.list")
local process = require("git.changes.process")

local M = {
  start = process.start,
  run = process.run,
  git = process.git,
  list = listing.list,
  sort_for_tree = listing.sort_for_tree,
  show = content.show,
  head_text = content.head_text,
  staged_renames = content.staged_renames,
  index_text = index.index_text,
  stage = index.stage,
  stage_text = index.stage_text,
  blame = require("git.changes.blame").line,
}

function M.repo(dir)
  local result = process.run(dir, {
    "rev-parse", "--path-format=absolute", "--show-toplevel", "--absolute-git-dir", "--git-common-dir",
  })
  local toplevel, gitdir, commondir = result.stdout:match("^(/.-)\n(/.-)\n(/.-)\n$")
  if not toplevel then
    return nil, vim.trim(result.stderr)
  end
  return { toplevel = toplevel, gitdir = gitdir, commondir = commondir }
end

return M
