local task = require("git.repo.task")
local process = require("git.repo.process")
local parse = require("git.repo.parse")
local names = require("git.repo.names")
local files = require("git.repo.files")
local messages = require("git.repo.messages")
local worktrees = require("git.repo.worktrees")
local plural = require("text").plural
local M = {}

local shown_items = 12

local status_words = {
  A = "added", M = "modified", D = "deleted", R = "renamed", C = "copied", T = "type changed", U = "conflict",
  ["?"] = "untracked",
}

local function other_heads(repo, except)
  local hashes = {}
  for _, tree in ipairs(worktrees.list(repo)) do
    local excluded = vim.tbl_contains(except.paths or {}, tree.path) or except.ref and tree.ref == except.ref
    if tree.hash and not excluded then
      hashes[#hashes + 1] = tree.hash
    end
  end
  return hashes
end

local function kept_revisions(repo, except)
  local args = { "--not" }
  local function keep(prefix, option)
    local name = except.ref and names.without(except.ref, prefix)
    if name then
      args[#args + 1] = "--exclude=" .. name
    end
    if option == "--remotes" then
      args[#args + 1] = "--exclude=*/HEAD"
    end
    args[#args + 1] = option
  end
  keep("refs/heads/", "--branches")
  keep("refs/tags/", "--tags")
  keep("refs/remotes/", "--remotes")
  vim.list_extend(args, other_heads(repo, except))
  return vim.list_extend(args, except.also or {})
end

function M.commit_item(hash, author, time, subject)
  local day = os.date("%d.%m.%Y", tonumber(time))
  return {
    hash = hash, mark = hash, text = messages.readable(("%s  %s (%s, %s)"):format(hash:sub(1, 8), subject, author, day)),
  }
end

function M.commit_items(repo, revisions)
  local items = {}
  local args = vim.list_extend({ "log", "-z", "--date-order", "--format=%H%x00%aN%x00%at%x00%s" }, revisions)
  args[#args + 1] = "--"
  parse.records(process.read(repo, args), 4, function(record)
    items[#items + 1] = M.commit_item(unpack(record))
  end)
  return items
end

function M.lost_commits(repo, hash, except)
  local revisions = vim.list_extend({ hash }, kept_revisions(repo, except))
  return {
    items = M.commit_items(repo, revisions), one = "commit exists nowhere else:", many = "commits exist nowhere else:",
  }
end

function M.copied_commits(items)
  return {
    items = items, one = "commit is on the server already and gets a new copy:",
    many = "commits are on the server already and get new copies:",
  }
end

local function file_item(root, file)
  local counts = file.added and (" +%d -%d"):format(file.added, file.removed) or ""
  return {
    mark = file.status .. file.path .. files.stamp(root .. "/" .. file.path),
    text = messages.readable(("%s  %s%s"):format(status_words[file.status], file.path, counts)),
  }
end

function M.lost_files(root, list, one, many)
  local items = {}
  for _, file in ipairs(list) do
    items[#items + 1] = file_item(root, file)
    task.breathe()
  end
  return { items = items, one = one or "uncommitted file:", many = many or "uncommitted files:" }
end

function M.describe(sections)
  local lines, marks = { ignored = sections.ignored }, {}
  for _, section in ipairs(sections) do
    local count = #section.items
    if count > 0 then
      lines[#lines + 1] = plural(count, section.one, section.many)
    end
    for i, item in ipairs(section.items) do
      marks[#marks + 1] = item.mark
      if i <= shown_items then
        lines[#lines + 1] = "  " .. item.text
      end
    end
    if count > shown_items then
      lines[#lines + 1] = "  and " .. (count - shown_items) .. " more"
    end
  end
  lines.token = #lines > 0 and vim.fn.sha256(table.concat(marks, "\n")) or nil
  return lines
end

return M
