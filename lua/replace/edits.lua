local M = {}

function M.apply(text, edits)
  local parts, copied = {}, 0
  for _, edit in ipairs(edits) do
    table.insert(parts, text:sub(copied + 1, edit.start))
    table.insert(parts, edit.replacement)
    copied = edit.finish
  end
  table.insert(parts, text:sub(copied + 1))
  return table.concat(parts)
end

function M.inverse(text, edits)
  local shift, inverse = 0, {}
  for index, edit in ipairs(edits) do
    local start = edit.start + shift
    inverse[index] = {
      start = start, finish = start + #edit.replacement, replacement = text:sub(edit.start + 1, edit.finish),
    }
    shift = shift + #edit.replacement - (edit.finish - edit.start)
  end
  return inverse
end

function M.without_overlaps(edits)
  table.sort(edits, function(one, other)
    if one.start ~= other.start then
      return one.start < other.start
    end
    return one.finish > other.finish
  end)
  local kept, last = {}, nil
  for _, edit in ipairs(edits) do
    if not last or edit.start >= last.finish and edit.start > last.start then
      table.insert(kept, edit)
      last = edit
    end
  end
  return kept
end

function M.line_counter(text)
  local row, line_start = 0, 0
  return function(offset)
    local line_break = text:find("\n", line_start + 1, true)
    while line_break and line_break <= offset do
      row, line_start = row + 1, line_break
      line_break = text:find("\n", line_start + 1, true)
    end
    return row, offset - line_start
  end
end

function M.positions(text, edits)
  local place_of = M.line_counter(text)
  return vim.tbl_map(function(edit)
    local row, column = place_of(edit.start)
    local end_row, end_column = place_of(edit.finish)
    return { row = row, column = column, end_row = end_row, end_column = end_column }
  end, edits)
end

return M
