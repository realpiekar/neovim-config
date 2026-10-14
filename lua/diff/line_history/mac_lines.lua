local git_changes = require("git.changes")
local M = {}

local swapped = { ["\r"] = "\n", ["\n"] = "\r" }
local literal_paths = { env = { GIT_LITERAL_PATHSPECS = "1" } }

local function log_fields(directory, options, revision, paths)
  local args = vim.iter({ "log", "-m", "--format=", "-z", options, revision, "--", paths }):flatten():totable()
  return vim.split(git_changes.git(directory, args, literal_paths), "\0", { plain = true })
end

local function blobs_to_compare(repo, revision, names)
  local blobs = {}
  local fields = log_fields(repo.toplevel, {
    "--raw", "--no-abbrev", "--no-renames", "--full-history", "--full-diff",
  }, revision, vim.tbl_keys(names))
  for index, field in ipairs(fields) do
    local old, new, status = field:match("^\n*:%d+ %d+ (%x+) (%x+) (%a)")
    if old and (names[fields[index + 1]] or status == "D") then
      blobs[old], blobs[new] = true, true
    end
  end
  return blobs
end

local function add_names(names, directory, revision, path)
  local has_new = false
  for _, field in ipairs(log_fields(directory, { "--name-only", "--follow" }, revision, { path })) do
    local name = field:gsub("^\n+", "")
    if name ~= "" and not names[name] then
      names[name], has_new = true, true
    end
  end
  return has_new
end

local function each_text(repo, blobs, visit)
  local output = git_changes.git(repo.toplevel, { "cat-file", "--batch" }, { stdin = table.concat(blobs, "\n") .. "\n" })
  local position = 1
  while position <= #output do
    local header_end = assert(output:find("\n", position, true), "no header of a blob")
    local hash, size = output:sub(position, header_end - 1):match("^(%x+) %a+ (%d+)$")
    position = header_end + 1
    if hash then
      visit(hash, output:sub(position, position + size - 1))
      position = position + size + 1
    end
  end
end

local function has_mac_lines(text)
  return select(2, text:gsub("\r", "")) > select(2, text:gsub("\n", ""))
end

local function write(path, text)
  local file = assert(io.open(path, "wb"))
  file:write(text)
  file:close()
end

local function real_path(repo, name)
  return vim.trim(git_changes.git(repo.toplevel, { "rev-parse", "--path-format=absolute", "--git-path", name }))
end

local function borrowing_repository(repo)
  local directory = vim.fn.tempname()
  local object_format = vim.trim(git_changes.git(repo.toplevel, { "rev-parse", "--show-object-format" }))
  git_changes.git(repo.toplevel, {
    "init", "--quiet", "--bare", "--template=", "--object-format=" .. object_format, directory,
  })
  vim.fn.mkdir(directory .. "/objects/info", "p")
  write(directory .. "/objects/info/alternates", real_path(repo, "objects") .. "\n")
  vim.uv.fs_copyfile(real_path(repo, "shallow"), directory .. "/shallow")
  return directory
end

local function replace_blobs(repo, directory, blobs)
  if not blobs[1] then
    return
  end
  local hashes, files = {}, {}
  each_text(repo, blobs, function(hash, text)
    if has_mac_lines(text) then
      hashes[#hashes + 1], files[#files + 1] = hash, directory .. "/" .. hash
      write(files[#files], (text:gsub("[\r\n]", swapped)))
    end
  end)
  if not files[1] then
    return
  end
  local written = git_changes.git(directory, { "hash-object", "-w", "--no-filters", "--stdin-paths" }, {
    stdin = table.concat(files, "\n") .. "\n",
  })
  local commands = {}
  for index, replacement in ipairs(vim.split(vim.trim(written), "\n")) do
    commands[index] = ("create refs/replace/%s %s\n"):format(hashes[index], replacement)
  end
  git_changes.git(directory, { "update-ref", "--stdin" }, { stdin = table.concat(commands) })
end

function M.repository_with_unix_lines(repo, revision, path)
  local directory = borrowing_repository(repo)
  local names, seen = { [path] = true }, {}
  repeat
    local blobs = blobs_to_compare(repo, revision, names)
    replace_blobs(repo, directory, vim.tbl_filter(function(hash)
      return not seen[hash]
    end, vim.tbl_keys(blobs)))
    seen = vim.tbl_extend("force", seen, blobs)
  until not add_names(names, directory, revision, path)
  return directory
end

return M
