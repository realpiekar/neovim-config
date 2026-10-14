local objects = require("git.objects")
local process = require("git.changes.process")
local M = {}

local join, missing_mode = process.join, objects.missing_mode
local commit_format = "%P%n%h %s%nAuthor: %an <%ae>%nDate:   %aI%n%n%B"
local status_patterns = {
  ["1"] = "^1 (..) %S+ %d+ %d+ (%d+) %x+ %x+ (.*)$",
  ["2"] = "^2 (..) %S+ %d+ %d+ (%d+) %x+ %x+ %S+ (.*)$",
  u = "^u (..) %S+ %d+ %d+ %d+ (%d+) %x+ %x+ %x+ (.*)$",
}
local most_listed_paths = 100

local function resolve(repo, revision)
  revision = revision == "" and "HEAD" or revision:gsub("^[~^]", "HEAD%0")
  return vim.trim(process.git(repo.toplevel, { "rev-parse", "--verify", revision .. "^0" }))
end

local function read_commit(repo, sha)
  local out = process.git(repo.toplevel, {
    "show", "--no-patch", "--no-show-signature", "--encoding=UTF-8", "--format=format:" .. commit_format, sha, "--",
  })
  local parents, text = out:gsub("\r\n", "\n"):match("^([^\n]*)\n(.*)$")
  return vim.split(text:gsub("\n?\n?$", ""), "\n", { plain = true }), parents:match("^%x+")
end

local function compared(repo, request)
  local revision = request.revision
  if request.commit then
    local target = resolve(repo, revision or "HEAD")
    local commit, parent = read_commit(repo, target)
    return parent, target, commit
  elseif not revision then
    local head = process.run(repo.toplevel, { "rev-parse", "--verify", "--quiet", "HEAD" })
    return vim.trim(head.code == 0 and head.stdout
      or process.git(repo.toplevel, { "hash-object", "-t", "tree", "--stdin" }, { stdin = "" }))
  end
  local from, dots, to = revision:match("^(.-)(%.%.%.?)(.*)$")
  if not from then
    return resolve(repo, revision)
  end
  local base, target = resolve(repo, from), resolve(repo, to)
  if dots == "..." then
    base = vim.trim(process.git(repo.toplevel, { "merge-base", base, target }))
  end
  return base, target
end

local function read_diff(repo, command, paths)
  local out = process.git(repo.toplevel, join(command, {
    "--raw", "--numstat", "-z", "--no-abbrev", "--find-renames", "--no-relative", "--",
  }, paths))
  local listed, entries, by_path, counted = {}, {}, {}, {}
  local next_field = out:gmatch("(%Z*)%z")
  local field = next_field()
  while field and field:sub(1, 1) == ":" do
    local old_mode, mode, old_oid, oid, status = field:match("^:(%d+) (%d+) (%x+) (%x+) (%a)")
    local path, oldpath = next_field(), nil
    if status == "R" or status == "C" then
      path, oldpath = next_field(), path
    end
    local entry = {
      path = path, oldpath = oldpath, status = status,
      old_mode = old_mode, mode = mode, old_oid = old_oid, oid = oid,
    }
    listed[#listed + 1], by_path[path] = entry, entry
    field = next_field()
  end
  while field do
    local added, removed, path = field:match("^(%S+)\t(%S+)\t(.*)$")
    if path == "" then
      next_field()
      path = next_field()
    end
    by_path[path].added, by_path[path].removed = tonumber(added), tonumber(removed)
    counted[path] = true
    field = next_field()
  end
  for _, entry in ipairs(listed) do
    if entry.status == "M" and entry.old_mode == entry.mode and not counted[entry.path] then
      by_path[entry.path] = nil
    else
      entries[#entries + 1] = entry
    end
  end
  return entries, by_path
end

local function read_status(repo, scope, paths)
  local out = process.git(repo.toplevel, join(scope, {
    "status", "--porcelain=v2", "-z", "--untracked-files=all", "--renames", "--",
  }, paths))
  local changes, untracked = {}, {}
  local next_record = out:gmatch("(%Z*)%z")
  for record in next_record do
    local kind = record:sub(1, 1)
    if kind == "?" then
      untracked[#untracked + 1] = record:sub(3):gsub("/$", "")
    elseif status_patterns[kind] then
      local status, mode, path = record:match(status_patterns[kind])
      changes[#changes + 1] = {
        path = path, oldpath = kind == "2" and next_record() or nil, status = status:gsub("%.", " "), mode = mode,
      }
    end
  end
  return changes, untracked
end

local function add_staging(repo, base, entries, by_path, changes)
  local hidden, old_sides = {}, {}
  for _, entry in ipairs(entries) do
    entry.status = "  "
  end
  for _, change in ipairs(changes) do
    local path, status = change.path, change.status
    local entry = by_path[path]
    if not entry then
      entry = {
        path = path, old_mode = missing_mode, mode = change.mode, old_oid = "", oid = "", added = 0, removed = 0,
      }
      entries[#entries + 1], by_path[path] = entry, entry
      hidden[#hidden + 1], old_sides[path] = path, entry
    end
    entry.status = status
    if change.oldpath then
      local both = { path, change.oldpath }
      entry.index_paths = status:find("^[RC]") and both or nil
      entry.worktree_paths = status:find("[RC]$") and both or nil
    end
  end
  if #hidden == 0 then
    return
  end
  local out = process.git(repo.toplevel, join(
    { "--literal-pathspecs", "ls-tree", "-r", "-z", base, "--" }, #hidden <= most_listed_paths and hidden or {}
  ))
  for mode, oid, path in out:gmatch("(%d+) %a+ (%x+)\t(%Z*)%z") do
    if old_sides[path] then
      old_sides[path].old_mode, old_sides[path].old_oid = mode, oid
    end
  end
end

local function count_lines(repo, tree, by_path, paths)
  if #paths == 0 then
    return
  end
  local index = vim.fn.tempname()
  local env = { GIT_INDEX_FILE = index }
  local listing = vim.tbl_map(function(path)
    return ("100644 %s 0\t%s\0"):format(tree, path)
  end, paths)
  process.git(repo.toplevel, {
    "-c", "core.splitIndex=false", "-c", "core.fsmonitor=false", "-c", "core.protectNTFS=false",
    "-c", "core.protectHFS=false", "update-index", "-z", "--index-info",
  }, { stdin = table.concat(listing), env = env })
  local stats = process.git(repo.toplevel, {
    "-c", "core.fsmonitor=false", "diff-index", "--numstat", "-z", "--no-renames", "--diff-filter=d", tree,
  }, { env = env })
  os.remove(index)
  for added, removed, path in stats:gmatch("(%S+)\t(%S+)\t(%Z*)%z") do
    by_path[path].added, by_path[path].removed = tonumber(added), tonumber(removed)
  end
end

local function add_untracked(repo, base, entries, by_path, paths)
  local new, replaced = {}, {}
  for _, path in ipairs(paths) do
    local stat = vim.uv.fs_lstat(repo.toplevel .. "/" .. path)
    if stat then
      local entry = by_path[path]
      if entry then
        entry.status = entry.status:sub(1, 1) .. "?"
      else
        entry = { path = path, status = "??", old_mode = missing_mode, old_oid = "", oid = "" }
        entries[#entries + 1], by_path[path] = entry, entry
      end
      entry.mode = stat.type == "link" and objects.symlink_mode or stat.type == "directory" and objects.submodule_mode or "100644"
      if stat.type == "directory" then
        entry.added, entry.removed = 1, entry.removed or 0
      else
        entry.added, entry.removed = 0, 0
        table.insert(entry.old_mode == missing_mode and new or replaced, path)
      end
    end
  end
  count_lines(repo, objects.empty_tree(base), by_path, new)
  count_lines(repo, base, by_path, replaced)
end

function M.sort_for_tree(entries)
  local keys = {}
  for _, entry in ipairs(entries) do
    keys[entry] = entry.path:gsub("([^/]*)/", "\1%1\0"):gsub("%Z*$", "\2%0", 1)
  end
  table.sort(entries, function(a, b)
    return keys[a] < keys[b]
  end)
end

function M.list(repo, request)
  local paths = request.paths or {}
  local scope = #paths > 0 and {
    "--git-dir", repo.gitdir, "--work-tree", repo.toplevel, "-C", request.cwd or vim.fn.getcwd(),
  } or {}
  local base, target, commit = compared(repo, request)
  local command = target and { "diff-tree", "--root", "--no-commit-id", "-r" }
    or { "-c", "diff.autoRefreshIndex=false", "diff" }
  local entries, by_path = read_diff(repo, join(scope, command, { base }, { target }), paths)
  if not target then
    local changes, untracked = read_status(repo, scope, paths)
    add_staging(repo, base, entries, by_path, changes)
    add_untracked(repo, base, entries, by_path, untracked)
  end
  M.sort_for_tree(entries)
  return { base = base, target = target, entries = entries, commit = commit }
end

return M
