local log = require("git.log")
local words = require("text")
local M = {}

local shown_branches = 6
local wrapped_length = 50

local function moment(time)
  return os.date("%d.%m.%Y", time) .. " at " .. (os.date("%H:%M", time):gsub("^0", ""))
end

local function person(name, email)
  return words.clean(name) .. " <" .. words.clean(email) .. ">"
end

local function add_labels(rows, labels, width)
  local room = 0
  for index, label in ipairs(labels or {}) do
    local chip = log.chip(label, width - 6)
    local size = words.width(chip[1]) + 1
    if index == 1 then
      rows[#rows + 1] = {}
    end
    if size > room then
      rows[#rows + 1], room = {}, width - 1
    end
    vim.list_extend(rows[#rows], { { " " }, chip })
    room = room - size
  end
end

local function add_branches(rows, branches, all)
  if not branches or #branches == 0 then
    return
  end
  local names = all and branches or vim.list_slice(branches, 1, shown_branches)
  local row = {
    { " In " .. words.plural(#branches, "branch", "branches") .. ": ", "GitWindowMuted" },
    { table.concat(names, ", "), "GitWindowSubject" },
  }
  if #names < #branches then
    row[#row + 1] = { " " }
    row[#row + 1] = { "and " .. #branches - #names .. " more", "GitWindowLink", { kind = "all_branches" }, "GitWindowLinkHover" }
  end
  vim.list_extend(rows, { {}, row })
end

local function add_parents(rows, parents)
  if #parents < 2 then
    return
  end
  local row = { { " Merge of ", "GitWindowMuted" } }
  for index, hash in ipairs(parents) do
    row[#row + 1] = { index == 1 and "" or index == #parents and " and " or ", ", "GitWindowMuted" }
    row[#row + 1] = { hash:sub(1, 8), "GitWindowLink", { kind = "hash", hash = hash }, "GitWindowLinkHover" }
  end
  vim.list_extend(rows, { {}, row })
end

local function is_wrapped(line, following)
  return #line >= wrapped_length and not line:find("^%s") and following:find("^[%w\128-\255(\"'`]")
    and not following:find("^[%w-]+: ") and not following:find("^%d+[.)] ")
end

local function paragraphs(message)
  local lines, last = {}, ""
  for index, line in ipairs(vim.split(message, "\n", { plain = true })) do
    if index > 2 and is_wrapped(last, line) then
      lines[#lines] = lines[#lines] .. " " .. line
    else
      lines[#lines + 1] = line
    end
    last = line
  end
  return lines
end

function M.commit(commit, labels, all_branches, width)
  local rows = {}
  for index, line in ipairs(paragraphs(commit.message)) do
    rows[index] = { { " " .. words.clean(line), index == 1 and "GitWindowCurrent" or "GitWindowSubject" } }
  end
  vim.list_extend(rows, {
    {},
    { { " " .. commit.hash:sub(1, 8), "GitWindowSubject" }, { "  " .. person(commit.author, commit.email), "GitWindowMuted" } },
    { { " " .. moment(commit.time), "GitWindowMuted" } },
  })
  if commit.committer ~= commit.author or commit.committer_email ~= commit.email then
    rows[#rows + 1] = { { " Committed by " .. person(commit.committer, commit.committer_email), "GitWindowMuted" } }
    rows[#rows + 1] = { { " " .. moment(commit.committer_time), "GitWindowMuted" } }
  elseif math.abs(commit.committer_time - commit.time) >= 60 then
    rows[#rows + 1] = { { " Committed " .. moment(commit.committer_time), "GitWindowMuted" } }
  end
  add_parents(rows, commit.parents)
  add_labels(rows, labels, width)
  add_branches(rows, commit.branches, all_branches)
  return rows
end

local change_words = {
  { "staged", "staged" }, { "modified", "modified" }, { "untracked", "not tracked" }, { "conflicts", "in conflict" },
}

function M.changes(worktree)
  local rows = {
    { { " Uncommitted changes", "GitWindowCurrent" } },
    {},
    { { " " .. words.clean(worktree.name), "GitWindowSubject" }, { "  " .. (worktree.branch or "detached"), "GitWindowMuted" } },
    { { " " .. words.clean(vim.fn.fnamemodify(worktree.path, ":~")), "GitWindowMuted" } },
    {},
  }
  for _, word in ipairs(change_words) do
    local count = worktree.changes and worktree.changes[word[1]] or 0
    if count > 0 then
      rows[#rows + 1] = { { (" %s %s"):format(words.plural(count, "file"), word[2]), "GitWindowMuted" } }
    end
  end
  return rows
end

function M.stash(stash, entry)
  return {
    { { " " .. words.clean(entry.message), "GitWindowCurrent" } },
    {},
    { { " " .. entry.name .. (entry.branch and ", made on " .. entry.branch or ""), "GitWindowSubject" } },
    { { " " .. stash.hash:sub(1, 8) .. "  " .. moment(entry.time), "GitWindowMuted" } },
  }
end

return M
