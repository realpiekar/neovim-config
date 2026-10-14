local api = vim.api
local code_diff = require("diff.algorithm")
local diff_window = require("diff.window")
local hunk_list = require("diff.hunks")
local line_map = require("diff.split.line_map")
local M = {
  word_groups = { change = "ReviewChangeEmph", removed = "ReviewMinusEmph", added = "ReviewPlusInline" },
}
local line_priority, word_priority = 101, 102

local function paint_span(side, span, group)
  diff_window.mark_span(side.buf, side.ns, span, group, word_priority)
end

local function paint_words(sides, words)
  local indents = hunk_list.indent_spans(words)
  for index, name in ipairs({ "old", "new" }) do
    for _, span in ipairs(words[name]) do
      paint_span(sides[index], span, M.word_groups[span.kind])
    end
    for _, span in ipairs(indents[name]) do
      paint_span(sides[index], span, "ReviewChangeEmph")
    end
  end
end

local function paint_runs(side, lnum, runs, other_runs)
  for place, run in pairs(runs) do
    local other = other_runs[place] and other_runs[place].text or ""
    if run.text ~= other then
      local shared = place == 1 and code_diff.shared_start(run.text, other) or 0
      paint_span(side, { lnum = lnum, from = run.from + shared, to = run.from + #run.text }, "ReviewChangeEmph")
    end
  end
end

local function paint_spacing(sides, hunk)
  for offset = 0, hunk[2] - 1 do
    local old_lnum, new_lnum = hunk[1] + offset, hunk[3] + offset
    local old_runs = code_diff.space_runs(api.nvim_buf_get_lines(sides[1].buf, old_lnum - 1, old_lnum, true)[1])
    local new_runs = code_diff.space_runs(api.nvim_buf_get_lines(sides[2].buf, new_lnum - 1, new_lnum, true)[1])
    paint_runs(sides[1], old_lnum, old_runs, new_runs)
    paint_runs(sides[2], new_lnum, new_runs, old_runs)
  end
end

local function paint_lines(side, first, count, group)
  diff_window.mark_lines(side.buf, side.ns, first, count, {
    hl_group = group, hl_eol = true, priority = line_priority, strict = false,
  })
end

local function paint_hunk(view, hunk)
  local old, new = view.sides[1], view.sides[2]
  local changed = hunk[2] > 0 and hunk[4] > 0
  if not view.aligned then
    diff_window.mark_lines(new.buf, new.ns, hunk[3], hunk[4], {
      number_hl_group = changed and "ReviewChangeNumber" or "ReviewPlusNumber", priority = line_priority,
    })
  end
  paint_lines(old, hunk[1], hunk[2], changed and "ReviewChange" or "ReviewMinusEmph")
  paint_lines(new, hunk[3], hunk[4], changed and "ReviewChange" or "ReviewPlusEmph")
  if hunk.words then
    paint_words(view.sides, hunk.words)
  end
end

local function paint_fillers(hunks, index, side)
  local rows, total = {}, api.nvim_buf_line_count(side.buf)
  for _, hunk in ipairs(hunks) do
    local below, missing = line_map.filler(hunk, index)
    if missing > 0 then
      rows[below] = (rows[below] or 0) + missing
    end
  end
  local blank = { { (" "):rep(vim.o.columns), "ReviewFiller" } }
  for lnum, count in pairs(rows) do
    local lines = {}
    for row = 1, count do
      lines[row] = blank
    end
    api.nvim_buf_set_extmark(side.buf, side.ns, math.min(lnum, total) - 1, 0, {
      virt_lines = lines, virt_lines_above = lnum <= total,
    })
  end
end

function M.clear(view)
  for _, side in ipairs(view.sides) do
    if api.nvim_buf_is_valid(side.buf) then
      api.nvim_buf_clear_namespace(side.buf, side.ns, 0, -1)
    end
  end
end

function M.paint(view)
  M.clear(view)
  for _, hunk in ipairs(view.hunks) do
    if hunk[5] == "spacing" then
      paint_spacing(view.sides, hunk)
    else
      paint_hunk(view, hunk)
    end
  end
  for index, side in ipairs(view.sides) do
    if view.aligned then
      paint_fillers(view.hunks, index, side)
    end
    api.nvim__redraw({ win = view.wins[index], valid = false, flush = false })
  end
end

return M
