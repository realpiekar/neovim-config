local M = {}

function M.first_line(hunk, at)
  return hunk[at + 1] == 0 and hunk[at] + 1 or hunk[at]
end

function M.region(hunk)
  return { M.first_line(hunk, 1), hunk[2], M.first_line(hunk, 3), hunk[4] }
end

function M.merge(hunks)
  local groups, old_end, new_end = {}, nil, nil
  for _, hunk in ipairs(hunks) do
    local old, new = M.first_line(hunk, 1), M.first_line(hunk, 3)
    local group = groups[#groups]
    if old ~= old_end or new ~= new_end then
      group = { hunk[1], 0, hunk[3], 0, hunks = {} }
      groups[#groups + 1] = group
    end
    group[1] = group[2] == 0 and hunk[1] or group[1]
    group[3] = group[4] == 0 and hunk[3] or group[3]
    group[2], group[4] = group[2] + hunk[2], group[4] + hunk[4]
    table.insert(group.hunks, hunk)
    old_end, new_end = old + hunk[2], new + hunk[4]
  end
  return groups
end

local function indent_span(token, lnum, shared)
  return { lnum = lnum, from = token.from - #token.gap + shared, to = token.from }
end

function M.indent_spans(words)
  local spans = { old = {}, new = {} }
  for _, gap in ipairs(not vim.g.diff_ignore_whitespace and words.gaps or {}) do
    if gap[1].first then
      local shared = require("diff.algorithm").shared_start(gap[1].gap, gap[2].gap)
      table.insert(spans.old, indent_span(gap[1], gap.old, shared))
      table.insert(spans.new, indent_span(gap[2], gap.new, shared))
    end
  end
  return spans
end

function M.next_line(lines, cursor, forward, count)
  local step = forward and 1 or -1
  for index = forward and 1 or #lines, forward and #lines or 1, step do
    if (lines[index] - cursor) * step > 0 then
      return lines[math.max(math.min(index + (count - 1) * step, #lines), 1)]
    end
  end
end

return M
