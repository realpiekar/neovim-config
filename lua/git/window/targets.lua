local M = {}

function M.parents(window, entry)
  local parents = {}
  for _, hash in ipairs(entry.parents or {}) do
    parents[#parents + 1] = window.picture.entries[window.picture.row_of[hash]]
  end
  return parents
end

function M.children(window, entry)
  local straight, merged = {}, {}
  for row = (window.picture and window.picture.row_of[entry.hash] or 1) - 1, 1, -1 do
    local other = window.picture.entries[row]
    for index, hash in ipairs(other.parents) do
      if hash == entry.hash then
        table.insert(index == 1 and straight or merged, other)
      end
    end
  end
  return vim.list_extend(straight, merged)
end

function M.commit(window, hash)
  local row = window.picture and window.picture.row_of[hash]
  return { kind = "commit", item = row and window.picture.entries[row] or { hash = hash, parents = {}, subject = "" } }
end

function M.head(window)
  local head = window.refs.head
  for _, branch in ipairs(window.refs.locals) do
    if branch.name == head.branch then
      return { kind = "branch", item = branch }
    end
  end
  return M.commit(window, head.hash)
end

function M.in_log(window, row)
  local entry = window.picture and window.picture.entries[row]
  if not entry then
    return
  end
  return entry.uncommitted and { kind = "changes", item = entry.worktree } or { kind = "commit", item = entry }
end

function M.in_pane(window, pane, row)
  if pane == window.log then
    return M.in_log(window, row)
  elseif pane == window.info or pane == window.editor then
    local shown = window.shown
    return shown and shown.kind == "commit" and not shown.item.parents and M.commit(window, shown.item.hash) or shown
  end
  local target = pane.rows[row] and pane.rows[row].target
  return target and target.kind == "head" and M.head(window) or target
end

local function id_of(target)
  return target.item.path or target.item.hash
end

function M.same(one, other)
  return one and other and one.kind == other.kind and id_of(one) == id_of(other)
end

function M.shown_root(window)
  local target = window.details and window.details.target
  return target and target.kind == "changes" and target.item.path or window.repo.root
end

function M.commits_between(window, first, last)
  local commits = {}
  for row = first, last do
    local target = M.in_log(window, row)
    if target and target.kind == "commit" then
      commits[#commits + 1] = target.item
    end
  end
  return commits
end

return M
