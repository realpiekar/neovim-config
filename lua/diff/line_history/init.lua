local api, uv = vim.api, vim.uv
local committed_range = require("diff.line_history.committed_range")
local comparison = require("diff.signs.comparison")
local environment = require("git.environment")
local file_text = require("diff.signs.file_text")
local git_changes = require("git.changes")
local mac_lines = require("diff.line_history.mac_lines")
local regions = require("diff.review.regions")
local revision_buffer = require("diff.revision_buffer")
local M = {}

local separator, fields_per_commit = "\0", 4
local header_format = "%C(yellow)commit %H%Creset%nAuthor: %an <%ae>%nDate:   %ad"
local without_diff = "\n    (no diff for a merge, open it to see its changes)\n"

local function committed_path(repo, path)
  if git_changes.run(repo.toplevel, { "cat-file", "-e", "HEAD:" .. path }).code == 0 then
    return path
  end
  local rename = vim.iter(git_changes.staged_renames(repo)):find(function(rename)
    return rename.new == path
  end)
  return rename and rename.old
end

local function in_last_commit(repo, buf, path, first, last)
  local source = committed_path(repo, path)
  if not source then
    return nil, vim.fs.basename(path) .. " is not committed yet"
  end
  local head = file_text.parse_both(git_changes.head_text(repo, path), "", file_text.format_of(buf))
  local parts = comparison.compare(head, file_text.read_buffer(buf, head)).parts
  local from, to = committed_range.find(parts, first, last)
  if not from then
    return nil, "The selected lines are not committed yet"
  end
  return { repo = repo, revision = "HEAD", path = source, first = from, last = to }
end

local function find_place(buf, first, last)
  local name = api.nvim_buf_get_name(buf)
  local side = revision_buffer.parse(name)
  local file = side and vim.fs.joinpath(vim.b[buf].repo_root, side.path) or uv.fs_realpath(name) or name
  local repo = git_changes.repo(side and vim.b[buf].repo_root or vim.fs.dirname(file))
  local path = repo and (side and side.path or vim.fs.relpath(repo.toplevel, file))
  if not path then
    return nil, vim.fs.basename(file) .. " is not in a Git repository"
  elseif side and not vim.startswith(side.revision, ":") then
    return { repo = repo, revision = side.revision, path = path, first = first, last = last }
  end
  return in_last_commit(repo, buf, path, first, last)
end

function M.locate(buf, first, last)
  local place, problem = find_place(buf, first, last)
  if place and vim.bo[buf].fileformat == "mac" then
    local commit = git_changes.git(place.repo.toplevel, { "rev-parse", "--verify", place.revision .. "^{commit}" })
    place.revision = vim.trim(commit)
    place.repository = mac_lines.repository_with_unix_lines(place.repo, place.revision, place.path)
  end
  return place, problem
end

local function first_changed_line(change)
  local offset = 0
  while change.new[offset + 1] and change.new[offset + 1] == change.old[offset + 1] do
    offset = offset + 1
  end
  return change.new_start + offset
end

local function plain(text)
  return (text:gsub("\27%[[%d;]*m", ""))
end

local function commit_record(entry, header, message, patch, path)
  local commit = { entry = entry, hash = plain(entry):match("^%x+"), path = path }
  local change = regions.parse(plain(patch))[1]
  if change then
    commit.path, commit.old_path = change.new_path or path, change.old_path
    commit.lnum = first_changed_line(change)
  end
  local indented = message:gsub("[^\n]+", "    %0")
  commit.text = header .. "\n\n" .. indented .. (change and patch:gsub("^\n", "") or without_diff)
  return commit
end

function M.parser(path, on_commit)
  local rest, fields, before_first_commit = "", {}, true
  local function add(field)
    if before_first_commit then
      before_first_commit = false
      return
    end
    fields[#fields + 1] = field
    if #fields == fields_per_commit then
      local entry, header, message, patch = unpack(fields)
      local commit = commit_record(entry, header, message, patch, path)
      path, fields = commit.old_path or commit.path, {}
      on_commit(commit)
    end
  end
  return function(data)
    local at_end = data == nil
    local parts = vim.split(rest .. (at_end and separator or data), separator, { plain = true })
    rest = table.remove(parts)
    for _, part in ipairs(parts) do
      add(part)
    end
  end
end

function M.read(place, entry_format, on_commit, on_exit)
  local parse = M.parser(place.path, on_commit)
  return vim.system({
    "git", "--no-optional-locks", "-C", place.repository or place.repo.toplevel, "log", "--color", "--find-renames", "--no-ext-diff",
    "--no-textconv", "--no-show-signature", "--src-prefix=a/", "--dst-prefix=b/",
    "--format=%x00" .. entry_format .. "%x00" .. header_format .. "%x00%B%x00",
    ("-L%d,%d:%s"):format(place.first, place.last, place.path), place.revision, "--",
  }, {
    env = environment.clean(),
    clear_env = true,
    stdout = vim.schedule_wrap(function(_, data)
      parse(data)
    end),
  }, vim.schedule_wrap(function(result)
    if place.repository then
      vim.fn.delete(place.repository, "rf")
    end
    on_exit(result.code ~= 0 and result.signal == 0 and vim.trim(result.stderr) or nil)
  end))
end

return M
