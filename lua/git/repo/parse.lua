local task = require("git.repo.task")
local names = require("git.repo.names")
local M = {}

local ref_fields = {
  "%(refname)", "%(objectname)", "%(objecttype)", "%(*objectname)", "%(*objecttype)", "%(creatordate:unix)", "%(symref)",
  "%(upstream)", "%(upstream:track,nobracket)", "%(worktreepath)",
}
M.ref_format = table.concat(ref_fields, "%00") .. "%00"
M.plain_ref_format = "%(refname)%00%(objectname)%00%(symref)%00"
M.containing_format = "%(refname)%00%(symref)%00"
M.stash_format = "%H%x00%P%x00%ct%x00%gs"
M.log_format = "%H%x00%P%x00%aN%x00%aE%x00%at%x00%s"
M.commit_format = "%H%x00%P%x00%aN%x00%aE%x00%at%x00%cN%x00%cE%x00%ct%x00%B%x00"

local commit_field_count = 9

local function status_pattern(kind, skipped_fields)
  return "^" .. kind .. " (.)(.) (%S+) " .. ("%S+ "):rep(skipped_fields) .. "(.*)$"
end

local status_patterns = { ["1"] = status_pattern("1", 5), ["2"] = status_pattern("2", 6), u = status_pattern("u", 7) }

function M.records(text, width, each)
  local at = 1
  while true do
    local first, record = at, {}
    for i = 1, width do
      local stop = text:find("\0", at, true)
      if not stop then
        return first
      end
      record[i] = text:sub(at, stop - 1)
      at = stop + 1
    end
    if text:byte(at) == 10 then
      at = at + 1
    end
    each(record)
    task.breathe()
  end
end

function M.tokens(text)
  local at = 1
  return function()
    local stop = text:find("\0", at, true)
    if stop then
      local token = text:sub(at, stop - 1)
      at = stop + 1
      return token
    end
  end
end

function M.words(text)
  local list = {}
  for word in text:gmatch("%S+") do
    list[#list + 1] = word
  end
  return list
end

function M.config(text)
  local config = {}
  for entry in M.tokens(text) do
    local key, value = entry:match("^([^\n]*)\n(.*)$")
    config[key or entry] = value or "true"
  end
  return config
end

function M.distance(text)
  local behind, ahead = text:match("(%d+)%s+(%d+)")
  return tonumber(ahead), tonumber(behind)
end

local function add_upstream(branch, upstream, track)
  branch.upstream, branch.upstream_ref = names.short(upstream), upstream
  branch.gone = track == "gone"
  if not branch.gone then
    branch.ahead = tonumber(track:match("ahead (%d+)")) or 0
    branch.behind = tonumber(track:match("behind (%d+)")) or 0
  end
end

function M.refs(text)
  local found = { locals = {}, remotes = {}, tags = {}, remote_heads = {} }
  M.records(text, #ref_fields, function(record)
    local ref, hash, kind, peeled, peeled_kind, time, symref, upstream, track, path = unpack(record)
    local entry = { ref = ref, name = names.short(ref), hash = hash, time = tonumber(time) or 0 }
    if vim.startswith(ref, "refs/heads/") then
      if upstream ~= "" then
        add_upstream(entry, upstream, track)
      end
      entry.worktree = path ~= "" and path or nil
      table.insert(found.locals, entry)
    elseif vim.startswith(ref, "refs/remotes/") then
      if symref ~= "" then
        found.remote_heads[ref] = symref
      else
        table.insert(found.remotes, entry)
      end
    elseif kind == "commit" or peeled_kind == "commit" or peeled_kind == "tag" then
      entry.annotated, entry.object = kind == "tag", hash
      entry.hash = kind == "tag" and peeled or hash
      table.insert(found.tags, entry)
    end
  end)
  return found
end

function M.plain_refs(text)
  local hashes, remote_heads = {}, {}
  M.records(text, 3, function(record)
    local ref, hash, symref = unpack(record)
    if symref ~= "" and vim.startswith(ref, "refs/remotes/") then
      remote_heads[ref] = symref
    else
      hashes[ref] = hash
    end
  end)
  return hashes, remote_heads
end

function M.containing(text)
  local branches = {}
  M.records(text, 2, function(record)
    if record[2] == "" then
      branches[#branches + 1] = names.short(record[1])
    end
  end)
  return branches
end

function M.stashes(text)
  local stashes = {}
  M.records(text, 4, function(record)
    local hash, parents, time, subject = unpack(record)
    local branch, message = subject:match("^On ([^:]+): (.*)$")
    if not branch then
      branch, message = subject:match("^WIP on ([^:]+): (.*)$")
    end
    local index = #stashes
    stashes[index + 1] = {
      index = index, name = "stash@{" .. index .. "}", hash = hash, parent = parents:match("^%x+"), time = tonumber(time),
      branch = branch, message = message or subject, subject = subject,
    }
  end)
  return stashes
end

function M.worktrees(text, terminator)
  local trees, tree = {}, nil
  for entry in vim.gsplit(text, terminator, { plain = true }) do
    local key, value = entry:match("^(%S+) ?(.*)$")
    if key == "worktree" then
      tree = { path = value, main = #trees == 0, detached = false }
      trees[#trees + 1] = tree
    elseif key == "HEAD" then
      tree.hash = value:find("[^0]") and value or nil
    elseif key == "branch" then
      tree.branch, tree.ref = names.short(value), value
    elseif key == "detached" or key == "bare" then
      tree[key] = true
    elseif key == "locked" then
      tree.locked, tree.reason = true, value ~= "" and value or nil
    end
  end
  return trees
end

function M.log(text, each)
  return M.records(text, 6, function(record)
    each({
      hash = record[1], parents = M.words(record[2]), author = record[3], email = record[4], time = tonumber(record[5]),
      subject = record[6],
    })
  end)
end

local function status_letter(index, tree)
  if index == "A" or index == "R" or index == "C" then
    return tree == "D" and "D" or index
  end
  return (index == "D" or tree == "D") and "D" or (index == "T" or tree == "T") and "T" or "M"
end

local function tracked_file(kind, index, tree, module, path)
  local conflict, submodule = kind == "u", module:sub(1, 1) == "S"
  return {
    path = path,
    status = conflict and "U" or status_letter(index, tree),
    staged = not conflict and index ~= ".",
    modified = not conflict and tree ~= ".",
    conflict = conflict and index .. tree or nil,
    submodule = submodule,
    own_history = submodule and module:sub(2, 2) ~= "C" and index == ".",
  }
end

function M.status(text)
  local files, next_token = {}, M.tokens(text)
  for entry in next_token do
    local kind = entry:sub(1, 1)
    if kind == "?" or kind == "!" then
      files[#files + 1] = {
        path = entry:sub(3), status = kind, untracked = kind == "?", ignored = kind == "!",
        own_history = entry:sub(-1) == "/",
      }
    elseif status_patterns[kind] then
      local file = tracked_file(kind, entry:match(status_patterns[kind]))
      file.old_path = kind == "2" and next_token() or nil
      files[#files + 1] = file
    end
    task.breathe()
  end
  return files
end

local function by_path(files)
  local found = {}
  for _, file in ipairs(files) do
    found[file.path] = file
  end
  return found
end

local function add_line_counts(entry, next_token, files_by_path)
  local added, removed, path = entry:match("^(%S+)\t(%S+)\t(.*)$")
  if path == "" then
    next_token()
    path = next_token()
  end
  local file = files_by_path[path]
  if file then
    file.added, file.removed, file.binary = tonumber(added), tonumber(removed), added == "-"
  end
end

function M.line_counts(text, files)
  local next_token, files_by_path = M.tokens(text), by_path(files)
  for entry in next_token do
    add_line_counts(entry, next_token, files_by_path)
    task.breathe()
  end
end

local function changed_files(text)
  local files, files_by_path, next_token = {}, {}, M.tokens(text)
  for entry in next_token do
    local status = entry:match("^:.* (%a)%d*$")
    if status then
      local old_path = (status == "R" or status == "C") and next_token() or nil
      local file = { path = next_token(), old_path = old_path, status = status }
      files[#files + 1], files_by_path[file.path] = file, file
    else
      add_line_counts(entry, next_token, files_by_path)
    end
    task.breathe()
  end
  return files
end

function M.commit(text)
  local next_token, values, size = M.tokens(text), {}, commit_field_count
  for i = 1, commit_field_count do
    values[i] = next_token() or ""
    size = size + #values[i]
  end
  local message = values[9]:gsub("%s+$", "")
  return {
    hash = values[1], parents = M.words(values[2]), author = values[3], email = values[4], time = tonumber(values[5]),
    committer = values[6], committer_email = values[7], committer_time = tonumber(values[8]),
    message = message, subject = message:match("^[^\n]*"),
    files = changed_files((text:sub(size + 1):gsub("^[%z\n]+", ""))),
  }
end

return M
