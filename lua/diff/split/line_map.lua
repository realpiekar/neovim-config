local first_line = require("diff.hunks").first_line
local M = {}

function M.filler(hunk, side)
  local own = side * 2 - 1
  return first_line(hunk, own) + hunk[own + 1], math.max(hunk[5 - own] - hunk[own + 1], 0)
end

function M.opposite(hunks, side, lnum, from_removed)
  local own, other = side * 2 - 1, 5 - side * 2
  local shift = 0
  for _, hunk in ipairs(hunks) do
    local first, target = first_line(hunk, own), first_line(hunk, other)
    if lnum < first then
      break
    elseif from_removed and lnum == first and hunk[own + 1] == 0 then
      return target
    elseif lnum < first + hunk[own + 1] then
      return target + math.floor((lnum - first) * hunk[other + 1] / hunk[own + 1])
    end
    shift = target + hunk[other + 1] - first - hunk[own + 1]
  end
  return lnum + shift
end

function M.row_of(hunks, side, lnum)
  local row = lnum - 1
  for _, hunk in ipairs(hunks) do
    local below, missing = M.filler(hunk, side)
    if below > lnum then
      break
    end
    row = row + missing
  end
  return row
end

function M.line_at(hunks, side, row)
  local filled = 0
  for _, hunk in ipairs(hunks) do
    local below, missing = M.filler(hunk, side)
    if row < below - 1 + filled then
      break
    end
    filled = filled + missing
    if row < below - 1 + filled then
      return below
    end
  end
  return row - filled + 1
end

return M
