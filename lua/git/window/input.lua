local api = vim.api
local actions = require("git.actions")
local commit = require("git.window.commit")
local filters = require("git.filters")
local loader = require("git.window.load")
local navigation = require("git.window.navigation")
local panes = require("git.window.panes")
local review = require("git.window.review")
local targets = require("git.window.targets")
local popup = require("popup")
local view = require("git.window.view")
local words = require("text")
local selection = require("editing.selection")
local M = {}

function M.toggle_fold(window, pane, row)
  window.folds[row.fold] = not row.open
  if pane == window.tree then
    view.render_tree(window)
  else
    view.render_details(window)
  end
end

function M.labels_menu(window, labels)
  local items = {}
  for index, label in ipairs(labels) do
    items[index] = {
      label = label.icon .. " " .. words.shorten(label.text, 50),
      action = function()
        actions.menu(window, label.target.kind == "head" and targets.head(window) or label.target, window.menu_at)
      end,
    }
  end
  popup.menu(items, { at = window.menu_at })
end

function M.follow_link(window, target)
  if target.action then
    actions.run(target.action, window)
  elseif target.check then
    commit.toggle_files(window, target.check)
  elseif target.call then
    target.call()
  elseif target.filter then
    filters.open(window, target.filter, window.menu_at)
  elseif target.clear == "all" or target.kind == "clear" then
    loader.clear_filters(window)
  elseif target.clear then
    loader.set_filter(window, target.clear, nil)
  elseif target.kind == "row" then
    navigation.go_to_row(window, target.row)
  elseif target.kind == "hash" then
    loader.show_hash(window, target.hash)
  elseif target.kind == "more" then
    loader.load_more(window)
  elseif target.kind == "all_branches" then
    window.all_branches = true
    view.render_info(window)
  elseif target.kind == "labels" then
    M.labels_menu(window, target.labels)
  else
    navigation.select_in_tree(window, target)
  end
end

function M.open_target(window, target)
  local item = target.item
  if target.kind == "branch" or target.kind == "remote" or target.kind == "tag" then
    loader.toggle_branch_filter(window, item)
  elseif target.kind == "worktree" and not item.bare then
    window:open_worktree(item.path)
  elseif target.kind == "changes" then
    review.review(window, { dir = item.path })
  elseif target.kind == "commit" then
    review.review(window, { commit = item.hash })
  elseif target.kind == "stash" then
    review.review_stash(window, item)
  elseif target.kind == "file" then
    review.review_shown(window, item)
  end
end

local function row_link(row)
  for _, chunk in ipairs(row or {}) do
    local kind = chunk[3] and chunk[3].kind
    if kind == "more" or kind == "clear" or kind == "all_branches" then
      return chunk[3]
    end
  end
end

function M.open_here(window)
  local pane = panes.current(window)
  local index = pane:cursor()
  local row = pane:row(index)
  if row and row.fold then
    return M.toggle_fold(window, pane, row)
  end
  local link = pane ~= window.tree and row_link(row)
  if link then
    return M.follow_link(window, link)
  end
  local target = targets.in_pane(window, pane, index)
  if target then
    M.open_target(window, target)
  end
end

local function menu_of_selection(window, at)
  local first, last = selection.lines()
  local commits = targets.commits_between(window, first, last)
  if #commits < 2 then
    return false
  end
  window.log.marked = { first, last }
  actions.menu(window, { kind = "commits", items = commits }, at)
  return true
end

function M.menu_here(window, at, chosen)
  local pane = panes.current(window)
  if pane == window.log and selection.is_active() then
    if menu_of_selection(window, at) then
      return
    end
    vim.cmd("normal! \27")
  end
  local target = chosen or targets.in_pane(window, pane, pane:cursor())
  if target and target.kind == "head" then
    target = targets.head(window)
  end
  if target then
    actions.menu(window, target, at)
  end
end

local function step_in_log(window, right)
  local index = window.log:cursor()
  if targets.in_log(window, index) then
    local entry = window.picture.entries[index]
    local list = right and targets.parents(window, entry) or targets.children(window, entry)
    navigation.go_to_entry(window, list[1], right and "parent" or "child")
  end
end

local function parent_index(window, pane, index)
  local depth = pane.rows[index].depth
  for above = index - 1, 1, -1 do
    local other = pane.rows[above]
    if other.fold and (other.depth < depth or other.target.kind == "section" and pane == window.tree) then
      return above
    end
  end
end

function M.step_sideways(window, right)
  local pane = panes.current(window)
  if pane == window.log then
    return step_in_log(window, right)
  end
  local index = pane:cursor()
  local row = pane.rows[index]
  if not row or not row.depth then
    vim.cmd("normal! " .. (right and "l" or "h"))
  elseif row.fold and row.open ~= right then
    M.toggle_fold(window, pane, row)
  elseif right and row.fold then
    pane:go_to(math.min(index + 1, #pane.rows))
  elseif not right then
    local above = parent_index(window, pane, index)
    if above then
      pane:go_to(above)
    end
  end
end

function M.next_column(window, step)
  local columns = vim.tbl_filter(function(pane)
    return pane:visible()
  end, { window.tree, window.log, window.files, window.editor })
  local current = panes.current(window)
  current = current == window.info and window.files or current
  for index, pane in ipairs(columns) do
    if pane == current then
      return api.nvim_set_current_win(columns[(index + step - 1) % #columns + 1].win)
    end
  end
end

return M
