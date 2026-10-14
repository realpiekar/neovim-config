local api = vim.api
local comparison = require("diff.signs.comparison")
local tracked_buffer = require("diff.signs.tracked_buffer")
local old_side, new_side = comparison.old_side, comparison.new_side
local namespace = api.nvim_create_namespace("change_preview")
local first_line = require("diff.hunks").first_line
local M = {}

local function changed_middle(old, new)
  local head, tail = 0, 0
  while head < math.min(#old, #new) and old:byte(head + 1) == new:byte(head + 1) do
    head = head + 1
  end
  while tail < math.min(#old, #new) - head and old:byte(-tail - 1) == new:byte(-tail - 1) do
    tail = tail + 1
  end
  return head, tail
end

local function changed_words(change)
  local group = change.group
  local first = { old = first_line(group, old_side), new = first_line(group, new_side) }
  local spans = { old = {}, new = {} }
  local lines = {
    old = comparison.lines_of(change.old, group, old_side),
    new = comparison.lines_of(change.new, group, new_side),
  }
  local function add(side, row, from, to)
    table.insert(spans[side], { lnum = first[side] + row - 1, from = from, to = to })
  end
  for _, hunk in ipairs(require("diff.algorithm").hunks(lines.old, lines.new, nil, vim.g.diff_ignore_whitespace)) do
    for side, words in pairs(hunk.words and { old = hunk.words.old, new = hunk.words.new } or {}) do
      for _, word in ipairs(words) do
        add(side, word.lnum, word.from, word.to)
      end
    end
    for offset = 0, hunk[5] == "spacing" and hunk[2] - 1 or -1 do
      local left, right = lines.old[hunk[1] + offset], lines.new[hunk[3] + offset]
      local head, tail = changed_middle(left, right)
      add("old", hunk[1] + offset, head, #left - tail)
      add("new", hunk[3] + offset, head, #right - tail)
    end
  end
  return spans
end

local function clear()
  api.nvim_create_augroup("change_preview", {})
  for _, buf in ipairs(api.nvim_list_bufs()) do
    api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
  end
end

local function rows_in_buffer(state, change)
  local later_groups = change.staged and state.unstaged.groups or {}
  local to_buffer = comparison.translator(later_groups, old_side, new_side)
  local first = first_line(change.group, new_side)
  local rows, first_row, count = {}, nil, 0
  for lnum = first, first + change.group[4] - 1 do
    local row = to_buffer(lnum)
    if row then
      rows[lnum], first_row, count = row, first_row or row, count + 1
    end
  end
  return rows, first_row, count
end

local function show_added(buf, change, rows, spans)
  local group = change.group
  local line_group = group[2] == 0 and group[4] < #change.new.lines and "ReviewPlusEmph" or "ReviewPlus"
  for _, row in vim.spairs(rows) do
    api.nvim_buf_set_extmark(buf, namespace, row - 1, 0, {
      end_row = row, hl_group = line_group, hl_eol = true, priority = 1000, strict = false,
    })
  end
  for _, span in ipairs(spans) do
    if rows[span.lnum] then
      api.nvim_buf_set_extmark(buf, namespace, rows[span.lnum] - 1, span.from, {
        end_col = span.to, hl_group = "ReviewPlusInline", priority = 1001, strict = false,
      })
    end
  end
end

local function reveal_removed(win, lnum, count)
  local free = api.nvim_win_get_height(win) - 1 - vim.fn.winline()
  if vim.fn.line("w0") == lnum and free > 0 then
    vim.fn.winrestview({ topfill = math.min(count, free) })
  end
end

local function show_removed(win, change, first_row, count, spans)
  local buf, lnum, group = api.nvim_win_get_buf(win), api.nvim_win_get_cursor(win)[1], change.group
  local removed = require("diff.removed_lines")
  local chunks = removed.build({ lines = change.old.lines, like = buf }, group[1], group[2], {
    spans = spans, line_group = group[4] == 0 and "ReviewMinusEmph" or "ReviewMinus", win = win,
  })
  local above = first_row or group[3] == 0
  local anchor = { group[1], group[2], first_row or lnum, above and math.max(count, 1) or 0 }
  removed.place(buf, namespace, win, anchor, chunks)
  if above then
    reveal_removed(win, first_row or lnum, group[2])
  end
end

function M.show()
  local state, win = tracked_buffer.current(), api.nvim_get_current_win()
  if not state or package.loaded["diff.unified"] and require("diff.unified").view(win) then
    return
  end
  tracked_buffer.compute(state)
  local change = comparison.change_at(state, api.nvim_win_get_cursor(win)[1])
  if not change then
    return
  end
  clear()
  api.nvim__ns_set(namespace, { wins = { win } })
  local spans = changed_words(change)
  local rows, first_row, count = rows_in_buffer(state, change)
  show_added(state.buf, change, rows, spans.new)
  if change.group[2] > 0 then
    show_removed(win, change, first_row, count, spans.old)
  end
  api.nvim_create_autocmd({ "CursorMoved", "InsertEnter", "TextChanged", "BufLeave" }, {
    group = "change_preview", buffer = state.buf, callback = clear,
  })
end

return M
