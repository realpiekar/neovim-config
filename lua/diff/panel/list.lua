local api = vim.api
local chunks = require("git.chunks")
local review = require("diff.review")
local paint = require("diff.panel.paint")
local tree = require("diff.panel.tree")
local windows = require("diff.panel.windows")
local M = { paint = paint.paint }

local selection_ns = api.nvim_create_namespace("change_list_selection")
local current_file_mark, separator_mark = 1, 2

local function fold_label(node, width)
  local count = ("(%d)"):format(node.last - node.first + 1)
  local stats = paint.counts(node.added, node.removed, node.binary)
  local room = width - #count - chunks.width(stats) - 1
  local name = vim.fn.printf("%." .. math.max(room - 1, 0) .. "S", node.guide .. paint.folder_icon .. node.label)
  return vim.list_extend({
    { name .. " ", "Directory" },
    { count, "Comment" },
    { (" "):rep(math.max(room - api.nvim_strwidth(name), 1)), "Normal" },
  }, stats)
end

function M.label_folds(panel)
  local width, labels = api.nvim_win_get_width(panel.panel_win), {}
  for lnum, node in pairs(panel.rows) do
    if node.directory then
      labels[tostring(lnum)] = fold_label(node, width)
    end
  end
  vim.b[panel.buf].change_list_foldtext = labels
  api.nvim_buf_set_extmark(panel.buf, selection_ns, panel.header_lines - 1, 0, {
    id = separator_mark,
    virt_lines = { { { ("─"):rep(width), "WinSeparator" } } },
  })
end

function M.show_choice(panel)
  local lines = tree.header(panel)
  vim.bo[panel.buf].modifiable = true
  api.nvim_buf_set_lines(panel.buf, 0, #lines, false, lines)
  vim.bo[panel.buf].modifiable = false
  M.paint(panel)
  M.label_folds(panel)
end

function M.mark_current_file(panel, index)
  panel.current_file = index
  local node = panel.rows[panel.file_lnums[index]]
  api.nvim_buf_set_extmark(panel.buf, selection_ns, node.lnum - 1, #node.guide + #node.old, {
    id = current_file_mark,
    end_col = #node.guide + #node.label,
    hl_group = "QuickFixLine",
    priority = 50,
  })
end

function M.unmark_current_file(panel)
  api.nvim_buf_del_extmark(panel.buf, selection_ns, current_file_mark)
end

function M.marked_row(panel)
  return api.nvim_buf_get_extmark_by_id(panel.buf, selection_ns, current_file_mark, {})[1]
end

function M.render(panel)
  local content = tree.build(panel)
  panel.header_lines, panel.file_lnums = content.header_lines, content.file_lnums
  panel.rows, panel.nodes = content.rows, content.nodes
  vim.b[panel.buf].change_list_folds = content.folds
  vim.bo[panel.buf].modifiable = true
  api.nvim_buf_clear_namespace(panel.buf, selection_ns, 0, -1)
  api.nvim_buf_set_lines(panel.buf, 0, -1, false, content.lines)
  vim.bo[panel.buf].modifiable = false
  M.paint(panel)
  M.label_folds(panel)
  windows.fit(panel)
  vim.cmd("normal! zXzR")
  review.scan_moved(panel)
end

function M.adopt(panel, listing)
  panel.base, panel.target = listing.base, listing.target
  panel.entries, panel.commit = listing.entries, listing.commit
end

local function open_closed_folders(panel)
  local closed = {}
  for lnum = 1, api.nvim_buf_line_count(panel.buf) do
    local node = panel.rows[lnum]
    if node and node.directory and vim.fn.foldclosed(lnum) == lnum then
      closed[#closed + 1] = node.path
      vim.cmd.foldopen({ range = { lnum } })
    end
  end
  return closed
end

local function close_folders(panel, paths)
  for index = #paths, 1, -1 do
    local node = panel.nodes[paths[index]]
    if node then
      vim.cmd.foldclose({ range = { node.lnum } })
    end
  end
end

local function follow_selected(panel, view, selected)
  local same = selected and panel.nodes[selected.path]
  if #panel.entries == 0 then
    view.lnum = panel.header_lines + 1
  elseif same then
    view.lnum = same.lnum
  else
    local index = selected and not selected.directory and selected.first or 1
    view.lnum = panel.file_lnums[math.min(index, #panel.entries)]
    view.col = 0
  end
end

function M.update(panel, listing)
  api.nvim_win_call(panel.panel_win, function()
    local view = vim.fn.winsaveview()
    local selected = panel.rows[view.lnum]
    local closed = open_closed_folders(panel)
    M.adopt(panel, listing)
    M.render(panel)
    local shown = panel.shown.entry and panel.nodes[panel.shown.entry.path]
    panel.current_file = 0
    if shown then
      M.mark_current_file(panel, shown.first)
    end
    follow_selected(panel, view, selected)
    close_folders(panel, closed)
    vim.fn.winrestview(view)
  end)
end

return M
