local api = vim.api
local comparison_tab = require("diff.comparison_tab")
local review = require("diff.review")
local split_diff = require("diff.split")
local unified_diff = require("diff.unified")
local file_change = require("diff.panel.file_change")
local list = require("diff.panel.list")
local sides = require("diff.panel.sides")
local windows = require("diff.panel.windows")
local M = {}

local valid = require("diff.window").valid

local function place(panel, buf, base_buf)
  local focus, split = api.nvim_get_current_win(), base_buf ~= nil and panel.shown_layout == "split"
  panel.placing = true
  split_diff.close(panel.right_win)
  unified_diff.close(panel.right_win)
  if not split and valid(panel.left_win) then
    api.nvim_win_close(panel.left_win, false)
  end
  if valid(panel.right_win) then
    api.nvim_win_set_buf(panel.right_win, buf)
  else
    panel.right_win = api.nvim_open_win(buf, false, { split = "right", win = -1 })
  end
  if not split then
    panel.left_win = nil
  elseif valid(panel.left_win) then
    api.nvim_win_set_buf(panel.left_win, base_buf)
  else
    panel.left_win = api.nvim_open_win(base_buf, false, { split = "left", win = panel.right_win })
  end
  panel.placing = false
  if not valid(focus) then
    api.nvim_set_current_win(panel.right_win)
  end
end

local function revision_names(panel)
  local compared = panel.revision or panel.target
  return panel.names or {
    base = compared and (panel.base or "(none)"):sub(1, 8) or "HEAD",
    target = panel.target and panel.target:sub(1, 8) or "Working tree",
  }
end

local function show_split(panel, entry, first_time)
  local names = revision_names(panel)
  comparison_tab.set_title(panel.left_win, names.base, entry.oldpath or entry.path)
  comparison_tab.set_title(panel.right_win, names.target, entry.path)
  api.nvim_win_call(panel.right_win, function()
    split_diff.open(panel.left_win, panel.right_win)
    if first_time then
      split_diff.first_change(true)
    end
    if vim.fn.winline() > api.nvim_win_get_height(0) / 2 then
      vim.cmd("normal! zz")
    end
    split_diff.sync()
  end)
  api.nvim__redraw({ win = api.nvim_get_current_win(), statusline = true })
end

local function show_unified(panel, entry, base_buf, first_time)
  local win, names = panel.right_win, revision_names(panel)
  comparison_tab.set_title(win, names.base .. " → " .. names.target, entry.path)
  unified_diff.show(win, base_buf)
  local first = first_time and unified_diff.view(win).groups[1]
  if first then
    api.nvim_win_set_cursor(win, { math.max(first[3], 1), 0 })
    api.nvim_win_call(win, function()
      vim.cmd("normal! zv")
    end)
    unified_diff.reveal(win)
  end
end

function M.show_file(panel, index, buf, base_buf, first_time)
  local entry = panel.entries[index]
  local two_sided = file_change.exists(entry, "base") and file_change.exists(entry, "target")
  panel.shown_layout = two_sided and panel.layout or "unified"
  place(panel, buf, base_buf)
  list.mark_current_file(panel, index)
  panel.shown = { entry = entry, index = index, base = panel.base, buf = buf }
  if panel.shown_layout == "split" then
    show_split(panel, entry, first_time)
  else
    show_unified(panel, entry, base_buf, first_time)
  end
  windows.fit(panel)
  review.decorate(panel)
end

function M.show_message(panel)
  local buf, loaded = sides.scratch_buffer(panel, "message", panel.commit)
  if not loaded then
    api.nvim_buf_set_name(buf, ("change-commit://%s//%s//%d"):format(panel.origin.id, panel.target, panel.tab))
    vim.bo[buf].filetype = "gitcommit"
  end
  place(panel, buf)
  list.unmark_current_file(panel)
  review.refresh(panel.tab)
end

function M.show_nothing(panel)
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  place(panel, buf)
  panel.shown = { index = 1, buf = buf }
  review.refresh(panel.tab)
end

return M
