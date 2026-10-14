local api = vim.api
local first_line = require("diff.hunks").first_line
local registry = require("diff.registry")
local shown = require("diff.review.shown")
local strip = require("diff.review.strip")
local M = {}
local sign_columns = 3
local width = sign_columns * 2 + 1

local function moved_spans(blocks, entry)
  local spans = {}
  local paths = { base = registry.side_path(entry, "base"), target = registry.side_path(entry, "target") }
  for _, block in ipairs(blocks) do
    local span = {}
    for side, path in pairs(paths) do
      if block[side].path == path then
        span[side] = { first = block[side].lnum, last = block[side].lnum + block[side].count - 1 }
      end
    end
    if next(span) then
      span.group = "ReviewRibbon" .. (#spans + 1) % 2 + 1
      spans[#spans + 1] = span
    end
  end
  return spans
end

local function covered(moved, side, range)
  if range.last < range.first then
    return true
  end
  for _, span in ipairs(moved) do
    if span[side] and span[side].first <= range.last and span[side].last >= range.first then
      return true
    end
  end
  return false
end

function M.spans(hunks, blocks, entry)
  local moved, spans = moved_spans(blocks, entry), {}
  for _, hunk in ipairs(hunks) do
    local base_start, target_start = first_line(hunk, 1), first_line(hunk, 3)
    local base = { first = base_start, last = base_start + hunk[2] - 1 }
    local target = { first = target_start, last = target_start + hunk[4] - 1 }
    if hunk[5] ~= "spacing" and not (covered(moved, "base", base) and covered(moved, "target", target)) then
      local group = hunk[4] == 0 and "ReviewMinusEmph" or hunk[2] == 0 and "ReviewPlusEmph" or "ReviewChange"
      spans[#spans + 1] = { base = base, target = target, group = group }
    end
  end
  return vim.list_extend(spans, moved)
end

local function row_finder(win, height)
  local view, last = api.nvim_win_call(win, vim.fn.winsaveview), vim.fn.line("w$", win)
  local top = view.topline - 1
  local hidden = api.nvim_win_text_height(win, { start_row = top, end_row = top, end_vcol = 0 }).fill - view.topfill
  return function(lnum)
    if lnum < view.topline then
      return lnum - top
    elseif lnum > last then
      return height + lnum - last
    end
    return api.nvim_win_text_height(win, { start_row = top, end_row = lnum - 1 }).all - hidden
  end
end

local function range_finder(win, height)
  local total, row_below = api.nvim_buf_line_count(api.nvim_win_get_buf(win)), row_finder(win, height)
  return function(range)
    if not range or range.last > total then
      return
    end
    local bottom = row_below(range.last)
    local top = range.last < range.first and bottom or row_below(range.first) - 1
    local size = math.min(bottom - top, height)
    if bottom < -2 then
      return { -size - 2, -2 }
    elseif top > height + 2 then
      return { height + 2, height + size + 2 }
    end
    return { top, bottom, visible = bottom >= 0 and top <= height }
  end
end

local function visible_bands(panel, spans, height)
  local bands = {}
  local base_range, target_range = range_finder(panel.left_win, height), range_finder(panel.right_win, height)
  for _, span in ipairs(spans) do
    local from, to = base_range(span.base), target_range(span.target)
    if (from and from.visible) or (to and to.visible) then
      bands[#bands + 1] = { from = from, to = to, group = span.group }
    end
  end
  return bands
end

local function shape(from, to)
  if from and to then
    return function(share)
      local eased = share * share * (3 - 2 * share)
      return from[1] + (to[1] - from[1]) * eased, from[2] + (to[2] - from[2]) * eased
    end
  end
  local own = from or to
  local middle = (math.max(own[1], 0) + own[2]) / 2
  return function(share)
    local reach = math.min((from and share or 1 - share) * 2, 1)
    return own[1] + (middle - own[1]) * reach, own[2] + (middle - own[2]) * reach
  end
end

local function fill(rows, band)
  local edges = shape(band.from, band.to)
  for column = 1, width do
    local top, bottom = edges((column - 1) / width)
    local next_top, next_bottom = edges(column / width)
    local first = math.floor(math.min(top, next_top) + 0.5) + 1
    local last = math.max(math.floor(math.max(bottom, next_bottom) + 0.5), first)
    for row = math.max(first, 1), math.min(last, #rows) do
      rows[row][column] = band.group
    end
  end
end

function M.rows(bands, height)
  local rows = {}
  for row = 1, height do
    rows[row] = { "WinSeparator" }
    for column = 2, width do
      rows[row][column] = ""
    end
  end
  for _, band in ipairs(bands) do
    fill(rows, band)
  end
  return rows
end

local function reserve_signs(win, wanted)
  local column = wanted and "yes:" .. sign_columns or "no"
  if vim.wo[win].signcolumn ~= column then
    vim.wo[win][0].signcolumn = column
  end
end

function M.update(panel, hunks)
  local win, entry = panel.right_win, panel.entries[panel.current_file]
  local spans = {}
  if shown.split_view(panel) then
    spans = entry and M.spans(hunks, panel.moved or {}, entry) or {}
    reserve_signs(win, #spans > 0)
  end
  if #spans == 0 then
    return strip.close(panel, "ribbons")
  end
  local height = strip.height(win)
  if height >= 1 then
    strip.show(panel, "ribbons", -1, M.rows(visible_bands(panel, spans, height), height), "Normal")
  end
end

return M
