local M = {
  directories = { "/tmp", "/var/tmp", "/dev/shm", vim.uv.os_tmpdir() },
}

local function real_path(path)
  return vim.uv.fs_realpath(path) or path
end

local function is_in_temporary_directory(file)
  return vim.iter(M.directories):any(function(directory)
    return vim.startswith(file, real_path(directory) .. "/")
  end)
end

function M.is_git_message(file)
  local filetype = vim.filetype.match({ filename = file })
  return filetype == "gitcommit" or filetype == "gitrebase"
end

function M.includes(file)
  file = real_path(file)
  return file:find("/.git/", 1, true) ~= nil or is_in_temporary_directory(file) or M.is_git_message(file)
end

return M
