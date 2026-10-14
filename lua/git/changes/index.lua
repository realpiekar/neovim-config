local content = require("git.changes.content")
local process = require("git.changes.process")
local symlink_mode = require("git.objects").symlink_mode
local words = require("text")
local M = {}

local index_writers = {}

local function exclusive(repo, work)
  local waiting = index_writers[repo.gitdir]
  if waiting then
    waiting[#waiting + 1] = coroutine.running()
    coroutine.yield()
  else
    waiting = {}
    index_writers[repo.gitdir] = waiting
  end
  local ok, result = pcall(work)
  local thread = table.remove(waiting, 1)
  if thread then
    vim.schedule(function()
      process.resume(thread)
    end)
  else
    index_writers[repo.gitdir] = nil
  end
  if not ok then
    error(result, 0)
  end
  return result
end

function M.stage(repo, entries, how)
  local unstaged, staged = {}, {}
  for _, entry in ipairs(entries) do
    local index, worktree = entry.status:sub(1, 1), entry.status:sub(2, 2)
    if worktree ~= " " then
      vim.list_extend(unstaged, entry.worktree_paths or { entry.path })
    end
    if index ~= " " and index ~= "?" then
      vim.list_extend(staged, entry.index_paths or { entry.path })
    end
  end
  local stage = how == "stage" or how == "toggle" and #unstaged > 0
  local paths = stage and unstaged or staged
  if #paths == 0 then
    return false
  end
  exclusive(repo, function()
    process.git(repo.toplevel, process.join({ "--literal-pathspecs" }, stage and { "add" } or { "reset", "-q" }, {
      "--pathspec-from-file=-", "--pathspec-file-nul",
    }), { stdin = table.concat(paths, "\0") })
  end)
  return true
end

local function index_entry(repo, path)
  local out = process.git(repo.toplevel, {
    "--literal-pathspecs", "ls-files", "-v", "--stage", "--modified", "-z", "--", path,
  })
  local entry
  for tag, mode, oid, stage in out:gmatch("(%a) (%d+) (%x+) (%d)\t%Z*%z") do
    if entry then
      entry.unchanged = false
    else
      entry = { mode = mode, oid = oid, stage = stage, unchanged = tag == "H" and mode ~= symlink_mode }
    end
  end
  return entry
end

function M.index_text(repo, path)
  local file = repo.toplevel .. "/" .. path
  local disk = content.read_file(file)
  local entry = index_entry(repo, path)
  if not entry then
    return
  end
  local text
  if entry.unchanged and disk and content.read_file(file) == disk then
    text = disk
  elseif entry.stage > "1" then
    text = ""
  else
    text = content.as_checked_out(repo, path, entry.oid, process.git(repo.toplevel, { "cat-file", "blob", entry.oid }))
  end
  return { text = text, entry = entry }
end

function M.stage_text(repo, path, text, expected)
  return exclusive(repo, function()
    local current = process.git(repo.toplevel, { "cat-file", "blob", expected.oid })
    local conversion = "--path=" .. path
    if current:find("\n", 1, true) and not content.has_filter(repo, path) then
      conversion = "--no-filters"
      text = words.only_lf(current) and words.only_crlf(text) and text:gsub("\r\n", "\n") or text
    end
    local oid = vim.trim(process.git(repo.toplevel, { "hash-object", "-w", "--stdin", conversion }, { stdin = text }))
    local entry = index_entry(repo, path)
    if not entry or entry.oid ~= expected.oid or entry.mode ~= expected.mode or entry.stage ~= expected.stage then
      return false
    end
    process.git(repo.toplevel, {
      "update-index", "--add", "--cacheinfo", ("%s,%s,%s"):format(entry.mode, oid, path),
    })
    return true
  end)
end

return M
