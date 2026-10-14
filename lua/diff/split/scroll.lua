local api = vim.api
local line_map = require("diff.split.line_map")
local M = {}

local function rows_between(win, first, last)
  if last < first then
    return 0
  end
  return api.nvim_win_text_height(win, { start_row = first - 1, end_row = last - 1 }).all
end

local function default_anchor_row(win, height)
  local top, last = vim.fn.line("w0", win), vim.fn.line("$", win)
  if top == 1 then
    return 0
  end
  local third = math.max(math.floor(height / 3), 1)
  local above = api.nvim_win_text_height(win, { start_row = 0, end_row = top - 2, max_height = third }).all
  local below = api.nvim_win_text_height(win, { start_row = top - 1, max_height = height * 2 }).all - height
  return math.min(math.max(math.min(above, third), height - 1 - below), rows_between(win, top, last) - 1, height - 1)
end

local function top_lines(view)
  return { vim.fn.line("w0", view.wins[1]), vim.fn.line("w0", view.wins[2]) }
end

local function reachable_line(wanted, top, bottom, total)
  local margin = vim.wo.scrolloff
  local low = top == 1 and 1 or top + margin
  local high = bottom >= total and total or bottom - margin
  return math.max(math.min(wanted, high), math.min(low, total), 1)
end

local function anchor_row(view, win, top, height)
  local pin = view.pin
  if pin and pin.win == win and pin.top == top then
    return math.max(pin.row, 0)
  end
  view.pin = nil
  return math.max(default_anchor_row(win, height), 0)
end

local function opposite_anchor(view, side, top, height)
  local win = view.wins[side]
  local row = anchor_row(view, win, top, height)
  if top == 1 and row == 0 then
    return 1, 0
  end
  local anchor = api.nvim_win_text_height(win, { start_row = top - 1, max_height = row + 1 }).end_row + 1
  return line_map.opposite(view.hunks, side, anchor, view.pin ~= nil), row
end

local function fold_start(lnum)
  local start = vim.fn.foldclosed(lnum)
  return start == -1 and lnum or start
end

local function top_showing(lnum, row)
  local top = fold_start(lnum)
  while top > 1 and row > 0 do
    local above = fold_start(top - 1)
    row = row - rows_between(0, above, top - 1)
    top = above
  end
  return top
end

local function sync_anchor(view, side)
  local leader, follower = view.wins[side], view.wins[3 - side]
  local height = vim.fn.getwininfo(leader)[1].height
  local total = api.nvim_buf_line_count(view.sides[3 - side].buf)
  local moved = not vim.deep_equal(view.tops, top_lines(view))
  local source = api.nvim_win_call(leader, vim.fn.winsaveview)
  local anchor, row
  if moved then
    anchor, row = opposite_anchor(view, side, source.topline, height)
  end
  api.nvim_win_call(follower, function()
    local target = vim.fn.winsaveview()
    local top = anchor and top_showing(math.min(anchor, total), row) or target.topline
    local bottom = api.nvim_win_text_height(0, { start_row = top - 1, max_height = height }).end_row + 1
    local lnum = reachable_line(line_map.opposite(view.hunks, side, source.lnum), top, bottom, total)
    if target.topline ~= top or target.lnum ~= lnum or target.leftcol ~= source.leftcol then
      vim.fn.winrestview({ topline = top, lnum = lnum, col = target.col, leftcol = source.leftcol, topfill = 0 })
    end
  end)
  view.tops = top_lines(view)
end

local function show_top_fillers(view, side)
  local source, fillers = vim.fn.winsaveview(), line_map.row_of(view.hunks, side, 1)
  local at_top = source.topline == 1 and source.topfill == 0
  if at_top and (not view.row or source.lnum == 1 and view.row > fillers) then
    source.topfill = math.min(fillers, vim.fn.winheight(0) - vim.fn.winline())
    vim.fn.winrestview({ topfill = source.topfill })
  end
  return source
end

local function sync_rows(view, side)
  local source = api.nvim_win_call(view.wins[side], function()
    return show_top_fillers(view, side)
  end)
  local other = 3 - side
  local row = line_map.row_of(view.hunks, side, source.topline) - source.topfill
  view.row = row
  local total = api.nvim_buf_line_count(view.sides[other].buf)
  api.nvim_win_call(view.wins[other], function()
    local target = vim.fn.winsaveview()
    local top = line_map.line_at(view.hunks, other, row)
    local topfill = 0
    if top <= total then
      topfill = math.min(line_map.row_of(view.hunks, other, top) - row, vim.fn.winheight(0) - 1)
    end
    top = math.min(top, total)
    if target.topline ~= top or target.topfill ~= topfill then
      vim.fn.winrestview({ topline = top, lnum = top, topfill = topfill })
    end
    vim.fn.winrestview({
      topline = top,
      topfill = topfill,
      leftcol = source.leftcol,
      lnum = reachable_line(line_map.opposite(view.hunks, side, source.lnum), top, vim.fn.line("w$"), total),
      col = source.col,
      curswant = source.curswant,
    })
  end)
end

function M.sync(view, side)
  if view.aligned then
    sync_rows(view, side)
  else
    sync_anchor(view, side)
  end
end

function M.realign(view, side)
  view.tops = nil
  M.sync(view, side)
end

function M.pin(view)
  view.pin = { win = api.nvim_get_current_win(), top = vim.fn.line("w0"), row = vim.fn.winline() - 1 }
  view.tops = nil
end

function M.reset(view)
  view.tops, view.pin = nil, nil
  view.row = view.aligned and view.row ~= 0 and view.row or nil
end

return M
