local graph = require("git.graph")
local time_slices = require("time_slices")
local words = require("text")
local M = {}

local icons = {
  head = "\u{f02b}", branch = "\u{e725}", remote = "\u{e725}", tag = "\u{f02b}", worktree = "\u{f07b}",
}
M.icons = icons

function M.midnight()
  local now = os.date("*t")
  return os.time({ year = now.year, month = now.month, day = now.day, hour = 0 })
end

function M.date(time, today, short)
  local at = os.date("*t", time)
  local clock = ("%d:%02d"):format(at.hour, at.min)
  if time >= today and time < today + 86400 then
    return "Today " .. clock
  elseif time >= today - 86400 and time < today then
    return short and "Yesterday" or "Yesterday " .. clock
  end
  local day = ("%02d.%02d.%d"):format(at.day, at.month, at.year)
  return short and day or day .. ", " .. clock
end

local function add_label(labels, hash, label)
  if hash then
    labels[hash] = labels[hash] or {}
    table.insert(labels[hash], label)
  end
end

local function label_branch(labels, branch, head, twin)
  local name = twin and twin.remote .. " & " .. branch.name or branch.name
  local current = head.branch == branch.name
  add_label(labels, branch.hash, {
    text = name, icon = current and icons.head or icons.branch, group = current and "GitWindowChipHead" or "GitWindowChipLocal",
    target = { kind = "branch", item = branch },
  })
end

function M.labels(refs, worktrees)
  local labels, twins, joined = {}, {}, {}
  for _, branch in ipairs(refs.remotes) do
    local place = branch.hash .. branch.branch
    twins[place] = twins[place] or branch
  end
  if refs.head.detached then
    add_label(labels, refs.head.hash, { text = "HEAD", icon = icons.head, group = "GitWindowChipHead", target = { kind = "head" } })
  end
  for _, branch in ipairs(refs.locals) do
    local place = branch.hash .. branch.name
    label_branch(labels, branch, refs.head, twins[place])
    joined[twins[place] or 0] = true
  end
  for _, tree in ipairs(worktrees) do
    if not tree.current then
      add_label(labels, tree.hash, {
        text = tree.name, icon = icons.worktree, group = "GitWindowChipWorktree", target = { kind = "worktree", item = tree },
      })
    end
  end
  for _, branch in ipairs(refs.remotes) do
    if not joined[branch] then
      add_label(labels, branch.hash, {
        text = branch.name, icon = icons.remote, group = "GitWindowChipRemote", target = { kind = "remote", item = branch },
      })
    end
  end
  for _, tag in ipairs(refs.tags) do
    add_label(labels, tag.hash, {
      text = tag.name, icon = icons.tag, group = "GitWindowChipTag", target = { kind = "tag", item = tag },
    })
  end
  return labels
end

function M.chip(label, width)
  return { " " .. label.icon .. " " .. words.shorten(words.clean(label.text), width) .. " ", label.group, label.target, "GitWindowChipHover" }
end

local function chips(picture, hash, room)
  local labels, row, used = picture.labels[hash], {}, 0
  for index, label in ipairs(labels or {}) do
    local left = #labels - index
    local chip = M.chip(label, math.min(28, room - (left > 0 and 10 or 5)))
    local size = words.width(chip[1]) + 1
    if room < 12 or used + size + (left > 0 and 5 or 0) > room then
      local more = " +" .. left + 1 .. " "
      row[#row + 1] = { " " }
      row[#row + 1] = { more, "GitWindowChipTag", { kind = "labels", labels = labels }, "GitWindowChipHover" }
      return row, used + #more + 1
    end
    row[#row + 1] = { " " }
    row[#row + 1] = chip
    used = used + size
  end
  return row, used
end

local function graph_chunks(picture, index)
  local drawn, limit = picture.layout.rows[index], picture.widest
  local cells, row = drawn.cells, { { " " } }
  local count = math.min(#cells, limit)
  for at = 1, count do
    local cell = cells[at]
    if at == limit and #cells > limit then
      cell = drawn.node > limit and { cells[drawn.node][1], drawn.color } or { "…", 0 }
    end
    local group = cell[2] > 0 and "GitWindowGraph" .. cell[2] or cell[1] ~= " " and "GitWindowMuted" or nil
    local last, jump = row[#row], drawn.jumps[at]
    if jump then
      row[#row + 1] = { cell[1], group, { kind = "row", row = jump }, "GitWindowArrowHover" }
    elseif last[2] == group and not last[3] then
      last[1] = last[1] .. cell[1]
    else
      row[#row + 1] = { cell[1], group }
    end
  end
  return row, count
end

local function subject_chunks(row, picture, text, group)
  local wanted = picture.filter.text
  local first, last
  if wanted then
    first, last = text:lower():find(wanted:lower(), 1, true)
  end
  if not first then
    row[#row + 1] = { text, group }
    return
  end
  row[#row + 1] = { text:sub(1, first - 1), group }
  row[#row + 1] = { text:sub(first, last), "Search" }
  row[#row + 1] = { text:sub(last + 1), group }
end

local function uncommitted_text(tree)
  return ("Uncommitted changes (%s) in %s"):format(words.plural(tree.changes.total, "file"), words.clean(tree.name))
end

function M.chunks(picture, index)
  local entry = picture.entries[index]
  if not entry then
    return picture.footer[index - #picture.entries]
  end
  local columns = picture.columns
  local row, used = graph_chunks(picture, index)
  local gap = math.max(columns.graph - used, 0) + 2
  row[#row + 1] = { (" "):rep(gap) }
  local room = columns.subject + columns.graph + 2 - used - gap
  if entry.uncommitted then
    row[#row + 1] = { words.fit(entry.subject, room), "GitWindowUncommitted" }
    return row
  end
  local subject = words.clean(entry.subject)
  local labels, taken = chips(picture, entry.hash, math.max(math.floor(room / 2), room - words.width(subject)))
  subject = words.fit(subject, room - taken)
  subject_chunks(row, picture, subject, #entry.parents > 1 and "GitWindowMergeSubject" or "GitWindowSubject")
  row[#row + 1] = { (" "):rep(room - taken - words.width(subject)) }
  vim.list_extend(row, labels)
  if columns.author > 0 then
    row[#row + 1] = { "  " .. words.pad(words.fit(words.clean(entry.author), columns.author), columns.author), "GitWindowAuthor" }
  end
  row[#row + 1] = { "  " .. words.pad(M.date(entry.time, picture.today, columns.short_date), columns.date), "GitWindowDate" }
  if columns.hash > 0 then
    row[#row + 1] = { "  " .. entry.hash:sub(1, columns.hash), "GitWindowHash" }
  end
  row.background = picture.tinted and picture.tinted[index] and "GitWindowCurrentBranch" or nil
  return row
end

local function share_of(counts, total, share)
  local passed = 0
  for size = 0, table.maxn(counts) do
    passed = passed + (counts[size] or 0)
    if passed >= total * share then
      return size
    end
  end
  return 0
end

local function measure(picture)
  local graphs, authors, commits = {}, {}, 0
  for index, entry in ipairs(picture.entries) do
    local cells = #picture.layout.rows[index].cells
    graphs[cells] = (graphs[cells] or 0) + 1
    if entry.author then
      authors[entry.author], commits = (authors[entry.author] or 0) + 1, commits + 1
    end
    time_slices.pause()
  end
  local names = {}
  for name, count in pairs(authors) do
    local size = words.width(name)
    names[size] = (names[size] or 0) + count
  end
  picture.usual_graph = share_of(graphs, #picture.entries, 0.8)
  picture.usual_author = share_of(names, commits, 0.95)
end

local function settle(before, wanted)
  return before and math.abs(before - wanted) <= 2 and before or wanted
end

function M.set_width(picture, width, before)
  local columns = { short_date = width < 90, hash = width >= 128 and 8 or 0 }
  columns.date = columns.short_date and 11 or 17
  columns.author = width < 82 and 0 or math.min(math.max(picture.usual_author, 6), width < 100 and 14 or 18)
  local fixed = 1 + 2 + columns.date + 2 + 1
  for _, size in ipairs({ columns.author, columns.hash }) do
    fixed = fixed + (size > 0 and size + 2 or 0)
  end
  local graph_width = math.min(math.max(picture.usual_graph, 3), math.max(3, math.floor((width - fixed) * 0.3)))
  columns.graph = settle(before and before.width == width and before.graph, graph_width)
  columns.subject = width - fixed - columns.graph
  columns.width = width
  picture.widest = math.max(columns.graph, math.floor((width - fixed) * 0.5))
  picture.columns = columns
end

local function own_commits(picture, head)
  local wanted, tinted, other = { [head] = true }, {}, false
  for index, entry in ipairs(picture.entries) do
    if wanted[entry.hash] then
      tinted[index] = true
      for _, parent in ipairs(entry.parents) do
        wanted[parent] = true
      end
    elseif not entry.uncommitted then
      other = true
    end
    time_slices.pause()
  end
  return other and tinted or nil
end

local function add_uncommitted(picture, data)
  local loaded, everything = {}, next(data.filter) == nil
  for _, commit in ipairs(data.commits) do
    loaded[commit.hash] = true
    time_slices.pause()
  end
  for _, tree in ipairs(data.worktrees) do
    if tree.changes and tree.changes.total > 0 and (everything or loaded[tree.hash] or not tree.hash) then
      table.insert(picture.entries, tree.current and 1 or #picture.entries + 1, {
        uncommitted = true, hash = "changes in " .. tree.path, parents = { tree.hash }, worktree = tree, subject = uncommitted_text(tree),
      })
    end
  end
end

function M.main_hash(refs)
  for _, group in ipairs({ refs.locals, refs.remotes }) do
    for _, branch in ipairs(group) do
      if branch.ref == refs.main_ref then
        return branch.hash
      end
    end
  end
end

function M.keeps_edges(filter)
  return not (filter.text or filter.user or filter.date)
end

local function footer(data)
  if #data.commits == 0 and next(data.filter) then
    return { {
      { "  No commits match the filters.  ", "GitWindowMuted" }, { "Clear filters", "GitWindowLink", { kind = "clear" }, "GitWindowLinkHover" },
    } }
  elseif #data.commits == 0 then
    return { { { "  No commits yet.", "GitWindowMuted" } } }
  elseif data.more then
    return { { { "  " }, { "Load more commits", "GitWindowLink", { kind = "more" }, "GitWindowLinkHover" } } }
  end
  return {}
end

function M.build(data, width, before)
  local picture = {
    entries = {}, row_of = {}, filter = data.filter, today = M.midnight(), count = #data.commits, more = data.more, footer = footer(data),
  }
  local edges = M.keeps_edges(data.filter)
  if edges and not data.filter.path then
    add_uncommitted(picture, data)
  end
  for _, commit in ipairs(data.commits) do
    picture.entries[#picture.entries + 1] = commit
    time_slices.pause()
  end
  for index, entry in ipairs(picture.entries) do
    picture.row_of[entry.hash] = index
    time_slices.pause()
  end
  local head = data.refs.head.hash
  picture.layout = graph.layout(picture.entries, {
    first = vim.list_extend({ M.main_hash(data.refs) }, { head }), head = head, edges = edges,
  })
  picture.labels = M.labels(data.refs, data.worktrees)
  picture.tinted = head and own_commits(picture, head)
  measure(picture)
  M.set_width(picture, width, before)
  return picture
end

return M
