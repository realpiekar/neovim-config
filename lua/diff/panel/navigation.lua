local api = vim.api
local comparison_tab = require("diff.comparison_tab")
local registry = require("diff.registry")
local split_diff = require("diff.split")
local unified_diff = require("diff.unified")
local list = require("diff.panel.list")
local queue = require("diff.panel.queue")
local M = {}

local function pending(panel)
  return panel.wanted or panel.opening
end

local function current_index(panel)
  local request = pending(panel)
  local node = request and panel.nodes[request.path]
  return node and node.first or panel.current_file
end

function M.go_to(panel, index, done)
  api.nvim_win_call(panel.panel_win, function()
    api.nvim_win_set_cursor(0, { panel.file_lnums[index], 0 })
    vim.cmd("normal! zv")
  end)
  queue.ask(panel, { path = panel.entries[index].path, done = done })
end

function M.move(panel, offset, wrap, done)
  local count, from = #panel.entries, current_index(panel)
  if from == 0 then
    from = panel.shown.index - (offset > 0 and 1 or 0)
  end
  local index = math.max(1, math.min(from + offset, count))
  if index == from and wrap then
    index = offset > 0 and 1 or count
  end
  if count == 0 or index == from then
    return false
  end
  M.go_to(panel, index, done)
  return true
end

function M.toggle_layout(panel)
  local index = current_index(panel)
  if index > 0 then
    panel.layout = panel.layout == "split" and "unified" or "split"
    M.go_to(panel, index)
  end
end

local function cursor_lnum(panel)
  return api.nvim_win_get_cursor(panel.panel_win)[1]
end

function M.selected(panel)
  return panel.rows[cursor_lnum(panel)]
end

function M.open_selected(panel, options)
  local node = M.selected(panel)
  if node and node.directory then
    if options.fold then
      vim.cmd("normal! za")
    end
  elseif node then
    queue.ask(panel, { path = node.path, side = options.side, focus = options.focus })
  elseif panel.commit and not options.side and cursor_lnum(panel) <= 2 then
    queue.ask(panel, { message = true, focus = options.focus })
  end
end

function M.follow_cursor(panel)
  local row, request = list.marked_row(panel), pending(panel)
  if request then
    row = request.path and panel.nodes[request.path].lnum - 1
  end
  if row ~= cursor_lnum(panel) - 1 then
    M.open_selected(panel, {})
  end
end

local function removed_below_cursor(win)
  local view, lnum = unified_diff.view(win), api.nvim_win_get_cursor(win)[1]
  for _, group in ipairs(view and view.groups or {}) do
    if group[4] == 0 and group[3] == lnum then
      return group[2]
    end
  end
  return 0
end

local function centered(jump)
  local top = vim.fn.line("w0")
  if not jump() then
    return false
  end
  local height, removed = api.nvim_win_get_height(0), removed_below_cursor(api.nvim_get_current_win())
  if removed > height / 2 then
    vim.cmd("normal! zt")
  elseif vim.fn.line("w0") ~= top or vim.fn.winline() + removed >= height then
    vim.cmd("normal! zz")
  end
  split_diff.pin()
  return true
end

function M.next_change(forward)
  local panel, win = registry.current_panel(), api.nvim_get_current_win()
  local module = unified_diff.view(win) and unified_diff or split_diff.side(win) and split_diff
  if not module then
    return false
  elseif not panel or not registry.is_side(panel, win) then
    module.next_change(forward)
    return true
  end
  local moved = centered(function()
    return module.next_change(forward)
  end) or M.move(panel, (forward and 1 or -1) * vim.v.count1, false, function()
    centered(function()
      return comparison_tab.land_on_change(forward)
    end)
  end)
  if not moved then
    api.nvim_echo({ { "No more changes", "WarningMsg" } }, false, {})
  end
  return true
end

return M
