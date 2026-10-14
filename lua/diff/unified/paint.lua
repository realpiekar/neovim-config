local api = vim.api
local code_diff = require("diff.algorithm")
local diff_window = require("diff.window")
local hunk_list = require("diff.hunks")
local registry = require("diff.registry")
local removed_lines = require("diff.removed_lines")
local M = {}
local line_priority, word_priority = 1000, 1001

local function emphasis(hunks)
  local old, new = {}, {}
  for _, hunk in ipairs(hunks) do
    if hunk.words then
      local indents = hunk_list.indent_spans(hunk.words)
      vim.list_extend(old, hunk.words.old)
      vim.list_extend(old, indents.old)
      vim.list_extend(new, hunk.words.new)
      vim.list_extend(new, indents.new)
    end
  end
  return old, new
end

local function paint_span(view, span)
  diff_window.mark_span(view.buf, view.ns, span, "ReviewPlusInline", word_priority)
end

local function paint_added(view, block, spans)
  local whole = block[2] == 0 and block[4] < api.nvim_buf_line_count(view.buf)
  diff_window.mark_lines(view.buf, view.ns, block[3], block[4], {
    hl_group = whole and "ReviewPlusEmph" or "ReviewPlus", hl_eol = true, priority = line_priority,
  })
  for _, span in ipairs(spans) do
    paint_span(view, span)
  end
end

local function paint_added_spacing(view, lnum, old_runs, new_runs)
  for place, run in pairs(new_runs) do
    local old = old_runs[place] and old_runs[place].text or ""
    if not vim.startswith(old, run.text) then
      local shared = place == 1 and code_diff.shared_start(old, run.text) or 0
      paint_span(view, { lnum = lnum, from = run.from + shared, to = run.from + #run.text })
    end
  end
end

local function column_after(runs, place)
  local column = place - 1
  for other, run in pairs(runs) do
    column = column + (other <= place and #run.text or 0)
  end
  return column
end

local function insert_removed_spacing(view, lnum, line, old_runs, new_runs)
  local tabstop = vim.bo[view.buf].tabstop
  for place, run in pairs(old_runs) do
    local kept = new_runs[place] and new_runs[place].text or ""
    if #kept < #run.text and vim.startswith(run.text, kept) then
      local column = column_after(new_runs, place)
      local _, cells = removed_lines.expand_tabs(line:sub(1, column), 0, tabstop)
      local blanks = removed_lines.expand_tabs(run.text:sub(#kept + 1), cells, tabstop)
      api.nvim_buf_set_extmark(view.buf, view.ns, lnum - 1, column, {
        virt_text = { { blanks, "ReviewMinusEmph" } },
        virt_text_pos = "inline",
      })
    end
  end
end

local function paint_spacing(view, hunk)
  local old_lines = api.nvim_buf_get_lines(view.base, hunk[1] - 1, hunk[1] + hunk[2] - 1, false)
  local new_lines = api.nvim_buf_get_lines(view.buf, hunk[3] - 1, hunk[3] + hunk[4] - 1, false)
  for offset, line in ipairs(new_lines) do
    local lnum = hunk[3] + offset - 1
    local old_runs, new_runs = code_diff.space_runs(old_lines[offset]), code_diff.space_runs(line)
    paint_added_spacing(view, lnum, old_runs, new_runs)
    insert_removed_spacing(view, lnum, line, old_runs, new_runs)
  end
end

local function capture_removed(view, block, spans, captured)
  local key = { block[1], block[2], block[4] == 0 and "all" or "part" }
  for _, span in ipairs(spans) do
    vim.list_extend(key, { span.lnum, span.from, span.to })
  end
  key = table.concat(key, ",")
  captured[key] = view.captured[key] or removed_lines.capture(view.base, block[1], block[2], {
    win = view.win,
    spans = spans,
    line_group = block[4] == 0 and "ReviewMinusEmph" or "ReviewMinus",
    label = function(lnum)
      return registry.moved_label_at(view.base, lnum)
    end,
  })
  return captured[key]
end

function M.paint(view)
  api.nvim_buf_clear_namespace(view.buf, view.ns, 0, -1)
  local changes = {}
  for _, hunk in ipairs(view.hunks) do
    if hunk[5] == "spacing" then
      paint_spacing(view, hunk)
    else
      changes[#changes + 1] = hunk
    end
  end
  view.removed = {}
  local captured = {}
  for _, block in ipairs(hunk_list.merge(changes)) do
    local old_spans, new_spans = emphasis(block.hunks)
    paint_added(view, block, new_spans)
    if block[2] > 0 then
      block.rows = capture_removed(view, block, old_spans, captured)
      view.removed[#view.removed + 1] = block
    end
  end
  view.captured = captured
end

function M.place_removed(view, top, bottom)
  local info = vim.fn.getwininfo(view.win)[1]
  local shape = table.concat({ info.textoff, info.leftcol, info.width }, ",")
  for _, block in ipairs(view.removed) do
    if block.shape ~= shape and block[3] >= top and block[3] <= bottom then
      local lines = removed_lines.fit(block.rows, view.win, info.leftcol)
      block.id = removed_lines.place(view.buf, view.ns, view.win, block, lines, block.id)
      block.shape = shape
    end
  end
  view.textoff = info.textoff
end

return M
