local api = vim.api
local big_files = require("big_files")
local comparison_tab = require("diff.comparison_tab")
local first_line = require("diff.hunks").first_line
local M = {}
local old_side, new_side = 1, 3

local function text_of(buf)
  return table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
end

local function views_of(buf)
  local views = {}
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if not comparison_tab.is_compared(win) then
      views[win] = api.nvim_win_call(win, vim.fn.winsaveview)
    end
  end
  return views
end

function M.new_line(hunks, lnum)
  local shift = 0
  for _, hunk in ipairs(hunks) do
    local first, old_count, new_count = first_line(hunk, old_side), hunk[2], hunk[4]
    if lnum < first then
      break
    elseif lnum < first + old_count then
      return first_line(hunk, new_side) + math.min(lnum - first, math.max(new_count - 1, 0))
    end
    shift = shift + new_count - old_count
  end
  return lnum + shift
end

local function show_same_text(views, hunks)
  for win, view in pairs(views) do
    view.lnum = M.new_line(hunks, view.lnum)
    view.topline = view.topline > 1 and M.new_line(hunks, view.topline) or 1
    api.nvim_win_call(win, function()
      vim.fn.winrestview(view)
    end)
  end
end

function M.if_changed(buf)
  local views = big_files.is_big(buf) and {} or views_of(buf)
  if next(views) == nil then
    vim.cmd.checktime(buf)
    return
  end
  local before, tick = text_of(buf), api.nvim_buf_get_changedtick(buf)
  vim.cmd.checktime(buf)
  if api.nvim_buf_is_loaded(buf) and api.nvim_buf_get_changedtick(buf) ~= tick then
    show_same_text(views, vim.text.diff(before, text_of(buf), { result_type = "indices" }))
  end
end

return M
