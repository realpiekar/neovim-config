local chunks = require("git.chunks")
local words = require("text")
local icons = require("git.log").icons
local M = {}

local folder_icon, stash_icon, lock_icon, filter_icon = "\u{f07b}", "\u{f187}", "\u{f023}", "\u{f0b0}"
local worktree_indent = 9
local operation_words = {
  rebase = "rebasing", merge = "merging", ["cherry-pick"] = "picking", revert = "reverting", am = "patching", bisect = "bisecting",
}

function M.line(width, left, right)
  local room, row = width - chunks.width(right) - (#right > 0 and 2 or 1), {}
  for _, chunk in ipairs(left) do
    local text = words.fit(chunk[1], room)
    row[#row + 1] = { text, chunk[2], chunk[3], chunk[4] }
    room = room - words.width(text)
    if text ~= chunk[1] then
      break
    end
  end
  if #right > 0 then
    row[#row + 1] = { (" "):rep(room + 1) }
    vim.list_extend(row, right)
  end
  return row
end

function M.nest(items, name_of)
  local root = { children = {}, folders = {} }
  for _, item in ipairs(items) do
    local parts = vim.split(name_of(item), "/", { plain = true })
    local node, path = root, ""
    for depth = 1, #parts - 1 do
      path = path .. parts[depth] .. "/"
      local folder = node.folders[path]
      if not folder then
        folder = { name = parts[depth], path = path, children = {}, folders = {} }
        node.folders[path] = folder
        node.children[#node.children + 1] = folder
      end
      node = folder
    end
    node.children[#node.children + 1] = { name = parts[#parts], item = item }
  end
  return root
end

local Builder = {}
Builder.__index = Builder

function Builder:add(key, depth, left, right, fields)
  local marker = fields.fold and (fields.open and "▾ " or "▸ ") or "  "
  table.insert(left, 1, { " " .. ("  "):rep(depth) .. marker, "GitWindowMuted" })
  local row = M.line(self.width, left, right or {})
  row.key, row.depth = key, depth
  self.rows[#self.rows + 1] = vim.tbl_extend("error", row, fields)
end

function Builder:is_open(key, default)
  local open = self.folds[key]
  if open == nil then
    return default ~= false
  end
  return open
end

function Builder:section(key, title, items, build, default)
  if #items == 0 then
    return
  end
  local open = self:is_open(key, default)
  self:add(key, 0, { { title, "GitWindowSection" } }, { { tostring(#items) .. " ", "GitWindowMuted" } }, {
    fold = key, open = open, target = { kind = "section", section = key },
  })
  if open then
    build(items)
  end
end

local function count_mark(marks, count, sign, group)
  if count and count > 0 then
    marks[#marks + 1] = { sign .. count .. " ", group }
  end
end

local function worktree_marks(tree, room)
  local marks, changes = {}, tree.changes or { total = 0, conflicts = 0 }
  local function word(text)
    marks[#marks + 1] = { text .. " ", "GitWindowMuted" }
  end
  if tree.operation then
    marks[#marks + 1] = { operation_words[tree.operation] .. " ", "GitWindowConflicts" }
  end
  count_mark(marks, changes.conflicts, "!", "GitWindowConflicts")
  count_mark(marks, changes.total, "●", "GitWindowChanges")
  if tree.locked then
    word(lock_icon)
  end
  if tree.missing then
    word("missing")
  elseif tree.problem then
    word("unreadable")
  elseif tree.merged and tree.behind > 0 then
    word("merged")
  else
    count_mark(marks, tree.ahead, "↑", "GitWindowAhead")
    count_mark(marks, tree.behind, "↓", "GitWindowBehind")
  end
  while #marks > 1 and chunks.width(marks) > room do
    table.remove(marks)
  end
  return marks
end

function Builder:worktree(tree)
  local place = tree.branch or tree.bare and "bare" or tree.operation_branch or "detached " .. (tree.hash or ""):sub(1, 8)
  local name = words.clean(tree.name)
  local room = self.width - worktree_indent - math.min(words.width(name), math.floor(self.width / 2))
  self:add("worktree " .. tree.path, 1, {
    { folder_icon .. " ", tree.current and "GitWindowHeadIcon" or "GitWindowWorktreeIcon" },
    { name, tree.current and "GitWindowCurrent" or tree.missing and "GitWindowMuted" or "GitWindowSubject" },
    { "  " .. words.clean(place), "GitWindowMuted" },
  }, worktree_marks(tree, room), { hash = tree.hash, target = { kind = "worktree", item = tree } })
end

local function branch_marks(builder, branch, current)
  local marks = {}
  if builder.filter_ref == branch.ref then
    marks[1] = { filter_icon .. " ", "GitWindowLink" }
  end
  if branch.worktree and not current then
    marks[#marks + 1] = { folder_icon .. " ", "GitWindowWorktreeIcon" }
  end
  if branch.gone then
    marks[#marks + 1] = { "gone ", "GitWindowMuted" }
  end
  count_mark(marks, branch.ahead, "↑", "GitWindowAhead")
  count_mark(marks, branch.behind, "↓", "GitWindowBehind")
  return marks
end

function Builder:branch(kind, branch, name, depth)
  local current = kind == "branch" and branch.name == self.refs.head.branch
  local icon_group = current and "GitWindowHeadIcon" or kind == "branch" and "GitWindowLocalIcon" or "GitWindowRemoteIcon"
  self:add(kind .. " " .. branch.name, depth, {
    { (current and icons.head or icons.branch) .. " ", icon_group }, { name, current and "GitWindowCurrent" or "GitWindowSubject" },
  }, branch_marks(self, branch, current), { hash = branch.hash, target = { kind = kind, item = branch } })
end

local function only_child(node)
  local names = {}
  while node.children and #node.children == 1 do
    names[#names + 1] = node.name
    node = node.children[1]
  end
  names[#names + 1] = node.name
  return node, table.concat(names, "/")
end

function Builder:nested(prefix, node, depth, leaf)
  for _, child in ipairs(node.children) do
    local shown, name = only_child(child)
    if shown.item then
      leaf(shown.item, name, depth)
    else
      local key = prefix .. shown.path
      local open = self:is_open(key)
      self:add(key, depth, { { folder_icon .. " ", "GitWindowMuted" }, { name, "GitWindowSubject" } }, {}, {
        fold = key, open = open, target = { kind = "folder" },
      })
      if open then
        self:nested(prefix, shown, depth + 1, leaf)
      end
    end
  end
end

function Builder:locals(branches)
  local leading, rest = {}, {}
  for index, branch in ipairs(branches) do
    local leads = branch.name == self.refs.head.branch or branch.ref == self.refs.main_ref
    table.insert(leads and index <= 2 and leading or rest, branch)
  end
  local function leaf(branch, name, depth)
    self:branch("branch", branch, name, depth)
  end
  for _, branch in ipairs(leading) do
    leaf(branch, branch.name, 1)
  end
  self:nested("local/", M.nest(rest, function(branch)
    return branch.name
  end), 1, leaf)
end

function Builder:remotes(branches)
  local by_remote = {}
  for _, branch in ipairs(branches) do
    by_remote[branch.remote] = by_remote[branch.remote] or {}
    table.insert(by_remote[branch.remote], branch)
  end
  local names = vim.tbl_keys(by_remote)
  table.sort(names)
  for _, remote in ipairs(names) do
    local key = "remote/" .. remote
    local open = self:is_open(key)
    self:add(key, 1, { { "\u{f0c2} ", "GitWindowMuted" }, { remote, "GitWindowSubject" } }, {}, {
      fold = key, open = open, target = { kind = "section", section = "remote", remote = remote },
    })
    if open then
      self:nested(key .. "/", M.nest(by_remote[remote], function(branch)
        return branch.branch
      end), 2, function(branch, name, depth)
        self:branch("remote", branch, name, depth)
      end)
    end
  end
end

function Builder:tags(tags)
  self:nested("tag/", M.nest(tags, function(tag)
    return tag.name
  end), 1, function(tag, name, depth)
    self:add("tag " .. tag.name, depth, { { icons.tag .. " ", "GitWindowMuted" }, { name, "GitWindowSubject" } },
      branch_marks(self, tag), { hash = tag.hash, target = { kind = "tag", item = tag } })
  end)
end

function Builder:stashes(stashes)
  for _, stash in ipairs(stashes) do
    self:add("stash " .. stash.hash, 1, {
      { stash_icon .. " ", "GitWindowStashIcon" }, { words.clean(stash.message), "GitWindowSubject" },
      { stash.branch and "  on " .. stash.branch or "", "GitWindowMuted" },
    }, {}, { hash = stash.parent, target = { kind = "stash", item = stash } })
  end
end

function Builder:head()
  local head = self.refs.head
  if head.hash then
    self:add("HEAD", 0, {
      { icons.head .. " ", "GitWindowHeadIcon" }, { "HEAD", "GitWindowCurrent" },
      { "  " .. (head.branch or "detached " .. head.hash:sub(1, 8)), "GitWindowMuted" },
    }, {}, { hash = head.hash, target = { kind = "head" } })
  end
end

function M.build(refs, worktrees, folds, width, filter_ref)
  local builder = setmetatable({ rows = {}, refs = refs, folds = folds, width = width, filter_ref = filter_ref }, Builder)
  builder:section("worktrees", "Worktrees", worktrees, function(trees)
    for _, tree in ipairs(trees) do
      builder:worktree(tree)
    end
  end)
  builder:head()
  builder:section("local", "Local", refs.locals, function(branches)
    builder:locals(branches)
  end)
  builder:section("remote", "Remote", refs.remotes, function(branches)
    builder:remotes(branches)
  end)
  builder:section("tags", "Tags", refs.tags, function(tags)
    builder:tags(tags)
  end, false)
  builder:section("stashes", "Stashes", refs.stashes, function(stashes)
    builder:stashes(stashes)
  end)
  return builder.rows
end

return M
