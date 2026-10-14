local api = vim.api
local region = require("diff.hunks").region
local M = {}

function M.group_at(groups, side, lnum, last)
  local own, above = side * 2 - 1, nil
  for _, group in ipairs(groups) do
    local first, count = group[own], group[own + 1]
    if lnum >= math.min(first, last) and lnum < first + math.max(count, 1) then
      return group
    elseif lnum == first + count then
      above = group
    end
  end
  return above
end

local function trimmed(part, own, first, last)
  local other = 4 - own
  local start, size, far_size = part[own], part[own + 1], part[other + 1]
  local skipped = math.max(first - start, 0)
  local cut = math.max(start + size - 1 - last, 0)
  local far_skipped = math.min(skipped, far_size)
  local kept = size - skipped - cut
  local far_kept = far_size - far_skipped
  return {
    [own] = start + skipped,
    [own + 1] = kept,
    [other] = part[other] + far_skipped,
    [other + 1] = cut > 0 and math.min(kept, far_kept) or far_kept,
  }
end

function M.parts_between(hunks, side, first, last, total)
  local own, parts = side * 2 - 1, {}
  for _, hunk in ipairs(hunks) do
    local part = region(hunk)
    local start = part[own]
    if part[own + 1] > 0 then
      part = trimmed(part, own, first, last)
      if part[own + 1] > 0 then
        parts[#parts + 1] = part
      end
    elseif (first < start or first == 1) and (last >= start or last >= total) then
      parts[#parts + 1] = part
    end
  end
  return parts
end

local function file_lines(buf, first, count)
  if api.nvim_buf_line_count(buf) == 1 and api.nvim_buf_call(buf, vim.fn.wordcount).bytes == 0 then
    return {}
  end
  return api.nvim_buf_get_lines(buf, first - 1, first - 1 + count, true)
end

function M.replace(view, parts, to, keep_cursor)
  local buf, source = view.sides[to].buf, view.sides[3 - to].buf
  local at, from = to * 2 - 1, 5 - to * 2
  local cursor = keep_cursor and vim.fn.line(".") or 0
  for index = #parts, 1, -1 do
    local part = parts[index]
    local start, stop = part[at], part[at] + part[at + 1]
    api.nvim_buf_set_lines(buf, start - 1, stop - 1, true, file_lines(source, part[from], part[from + 1]))
    if cursor >= start and cursor < stop and part[from + 1] < part[at + 1] then
      api.nvim_win_set_cursor(0, { math.min(start, vim.fn.line("$")), 0 })
    end
  end
  vim.bo[buf].undolevels = vim.bo[buf].undolevels
end

return M
