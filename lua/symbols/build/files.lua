local languages = require("symbols.languages")
local M = {}

local largest_file, longest_path, nothing_found_code = 1000 * 1000, 1000, 1
local left_out = {
  ".git/", "node_modules", "bower_components", "vendor", "Pods", "Carthage", ".build", "DerivedData",
  ".venv", "venv", "site-packages", "__pypackages__", ".tox", ".nox",
}
local generated_names = {
  "[-.]min%.[cm]?js$", "[-.]bundle%.[cm]?js$", "[._]generated%.%w+$", "%.gen%.%w+$", "%.g%.[jt]sx?$",
  "_pb2%.pyi?$", "_pb2_grpc%.pyi?$", "%.pb%.go$", "%.pb%.gw%.go$", "%.pb%.swift$", "%.grpc%.swift$", "zz_generated[^/]*$",
}

local function is_generated(path)
  for _, pattern in ipairs(generated_names) do
    if path:find(pattern) then
      return true
    end
  end
  return false
end

local function list_paths(root)
  local command = { "rg", "--no-config", "--files", "--hidden", "--no-messages", "--null" }
  for _, name in ipairs(left_out) do
    vim.list_extend(command, { "--glob", "!" .. name })
  end
  local result = vim.system(command, { cwd = root }):wait()
  assert(result.stdout ~= "" or result.code <= nothing_found_code, "Could not list the files: " .. result.stderr)
  return vim.split(result.stdout, "\0", { plain = true, trimempty = true })
end

local function is_worktree(git_file)
  local file = io.open(git_file)
  local text = file and file:read(4096) or ""
  if file then
    file:close()
  end
  return text:find("/worktrees/", 1, true) ~= nil
end

local function find_separate_folders(root, paths)
  local folders = {}
  for _, path in ipairs(paths) do
    local folder, name = path:match("^(.+/)([.p][^/]+)$")
    if name == "pyvenv.cfg" or name == ".git" and is_worktree(root .. "/" .. path) then
      table.insert(folders, folder)
    end
  end
  return folders
end

local function is_inside(path, folders)
  for _, folder in ipairs(folders) do
    if vim.startswith(path, folder) then
      return true
    end
  end
  return false
end

local function may_hold_definitions(path, available)
  local language = languages.of_path(path)
  if language and not available[language] or not language and not languages.may_be_script(path) then
    return false
  end
  return #path <= longest_path and not path:find("%c") and not is_generated(path)
end

local function stamp(path)
  local stat = vim.uv.fs_stat(path)
  if stat and stat.type == "file" and stat.size > 0 and stat.size <= largest_file then
    return ("%d.%d.%d"):format(stat.mtime.sec, stat.mtime.nsec, stat.size)
  end
end

function M.size(file_stamp)
  return tonumber(file_stamp:match("%d+$"))
end

function M.list(root, available)
  local paths, stamps = list_paths(root), {}
  local separate_folders = find_separate_folders(root, paths)
  for _, path in ipairs(paths) do
    if may_hold_definitions(path, available) and not is_inside(path, separate_folders) then
      stamps[path] = stamp(root .. "/" .. path)
    end
  end
  return stamps
end

return M
