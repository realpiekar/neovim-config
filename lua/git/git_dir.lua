local files = require("git.repo.files")
local names = require("git.repo.names")
local M = {}

function M.of(root)
  local link = root .. "/.git"
  local dir = (files.read(link) or ""):match("^gitdir: (.*)$")
  return dir and files.full_path(dir, root) or link
end

function M.repo_of(path)
  local root = vim.fs.root(path, ".git")
  root = root and vim.uv.fs_realpath(root)
  if not root then
    return
  end
  local gitdir = M.of(root)
  local shared = files.read(gitdir .. "/commondir")
  return { toplevel = root, gitdir = gitdir, commondir = shared and files.full_path(shared, gitdir) or gitdir }
end

function M.operation(git_dir)
  for _, dir in ipairs({ "/rebase-merge", "/rebase-apply" }) do
    if files.exists(git_dir .. dir) then
      local head = files.read(git_dir .. dir .. "/head-name") or ""
      return files.exists(git_dir .. dir .. "/applying") and "am" or "rebase", names.without(head, "refs/heads/")
    end
  end
  if files.exists(git_dir .. "/MERGE_HEAD") then
    return "merge"
  elseif files.exists(git_dir .. "/CHERRY_PICK_HEAD") then
    return "cherry-pick"
  elseif files.exists(git_dir .. "/REVERT_HEAD") then
    return "revert"
  end
  local step = (files.read(git_dir .. "/sequencer/todo") or ""):match("^%a+")
  if step then
    return step == "revert" and "revert" or "cherry-pick"
  end
  return files.exists(git_dir .. "/BISECT_LOG") and "bisect" or nil
end

function M.head(git_dir)
  local text = files.read(git_dir .. "/HEAD")
  if not text or text == "" then
    return
  end
  local ref = text:match("^ref: (.+)$")
  local operation, branch = M.operation(git_dir)
  return {
    branch = ref and names.short(ref) or branch, hash = not ref and text or nil, operation = operation,
    in_reftable = ref == "refs/heads/.invalid",
  }
end

return M
