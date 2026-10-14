local M = {}

local list_files = { "git", "ls-files", "-z", "--cached", "--others", "--exclude-standard" }

local function add_parents(directories, root, file)
  local parent = vim.fs.dirname(file)
  while parent ~= "." and not directories[root .. "/" .. parent] do
    directories[root .. "/" .. parent] = { recursive = false, reports_created = true }
    parent = vim.fs.dirname(parent)
  end
end

function M.find(repos, recursive, done)
  local directories = {}
  for root, git_dir in pairs(repos) do
    directories[root] = { recursive = recursive, reports_created = not recursive }
    directories[git_dir] = { recursive = false, reports_created = false }
  end
  local waiting = vim.tbl_count(repos)
  if recursive or waiting == 0 then
    done(directories)
    return
  end
  for root in pairs(repos) do
    vim.system(list_files, { cwd = root }, vim.schedule_wrap(function(result)
      for _, file in ipairs(vim.split(result.stdout or "", "\0", { plain = true, trimempty = true })) do
        add_parents(directories, root, file)
      end
      waiting = waiting - 1
      if waiting == 0 then
        done(directories)
      end
    end))
  end
end

return M
