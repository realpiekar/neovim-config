local M = {}

function M.is_repository(root)
  return vim.uv.fs_stat(root .. "/.git") ~= nil
end

function M.root()
  local directory = vim.uv.cwd() or vim.fn.getcwd()
  return vim.fs.root(directory, ".git") or directory
end

function M.is_too_wide(root)
  local home = vim.uv.fs_realpath(vim.uv.os_homedir()) .. "/"
  return not M.is_repository(root) and vim.startswith(home, root == "/" and root or root .. "/")
end

return M
