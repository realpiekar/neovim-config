local M = {}

local function run(cmd, opts)
  local thread = coroutine.running()
  vim.system(cmd, opts, vim.schedule_wrap(function(result)
    assert(coroutine.resume(thread, result))
  end))
  return coroutine.yield().stdout
end

local function shell_cwd(buf)
  local pid = vim.b[buf].terminal_job_pid
  if not pid then
    return
  elseif vim.fn.has("mac") == 0 then
    return vim.uv.fs_readlink("/proc/" .. pid .. "/cwd")
  end
  local opened = run({ "lsof", "-a", "-p", pid, "-d", "cwd", "-Fn" }, { env = { LC_ALL = "en_US.UTF-8" }, timeout = 1000 })
  return opened:match("\nn([^\n]+)")
end

local function project_files(root, links)
  local cmd = { "git", "ls-files", "-z", "--cached", "--others", "--exclude-standard" }
  if not vim.uv.fs_stat(vim.fs.joinpath(root, ".git")) then
    cmd = { "rg", "--files", "--null", "--hidden", "--no-ignore" }
    for _, link in ipairs(links) do
      vim.list_extend(cmd, { "--glob", "**/" .. vim.fs.basename(link.path):gsub("[*?%[%]{}\\]", "\\%0") })
    end
  end
  local names = vim.split(run(cmd, { cwd = root, timeout = 2000 }), "\0", { plain = true, trimempty = true })
  return vim.tbl_map(function(name)
    return vim.fs.joinpath(root, name)
  end, vim.list.unique(names))
end

local function readable(links, dirs)
  for _, link in ipairs(links) do
    local places = vim.tbl_map(function(dir)
      return vim.fs.normalize(vim.fs.joinpath(dir, link.path))
    end, dirs)
    if vim.startswith(link.path, "/") then
      table.insert(places, 1, link.path)
    end
    for _, file in ipairs(places) do
      if vim.fn.filereadable(file) == 1 then
        return { link = link, files = { file } }
      end
    end
  end
end

local function listed(links, projects)
  for _, project in ipairs(projects) do
    for _, link in ipairs(links) do
      local suffix = "/" .. link.path
      local files = vim.tbl_filter(function(file)
        return vim.endswith(file, suffix) and vim.fn.filereadable(file) == 1
      end, project.files)
      if #files > 0 then
        return { link = link, files = files, root = project.root }
      end
    end
  end
end

local function without_diff_prefix(links)
  local plain = {}
  for _, link in ipairs(links) do
    local path = link.path:match("^[abciow]/(.+)")
    if path then
      plain[#plain + 1] = vim.tbl_extend("force", link, { path = path })
    end
  end
  return plain
end

function M.find(links, buf, start)
  local dirs = vim.tbl_filter(function(dir)
    return vim.fn.isdirectory(dir) == 1
  end, { shell_cwd(buf) or start, start })
  local roots = vim.list.unique(vim.tbl_map(function(dir)
    return vim.fs.root(dir, ".git") or dir
  end, dirs))
  dirs = vim.list.unique(vim.list_extend(dirs, roots))
  local found = readable(links, dirs)
  if found then
    return found
  end
  local projects = vim.tbl_map(function(root)
    return { root = root, files = project_files(root, links) }
  end, roots)
  local plain = without_diff_prefix(links)
  return listed(links, projects) or readable(plain, dirs) or listed(plain, projects)
end

return M
