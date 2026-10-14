local marking = require("ui.search.everywhere.ranking.marks")
local scores = require("ui.search.everywhere.ranking.scores")
local words = require("ui.search.everywhere.ranking.words")
local find, min = string.find, math.min
local starts_word = words.starts
local M = {}

local function best_place(term, text, lower, first, last)
  local at = find(lower, term, first, true)
  local inside = at
  while at and at + #term - 1 <= last do
    if starts_word(text, at, first) then
      return at, at == first and scores.name_start or scores.word_start
    end
    at = find(lower, term, at + 1, true)
  end
  return inside, scores.inside_name
end

function M.points(term, text, lower, first, last, stem, short, marks)
  local at, points = best_place(term, text, lower, first, last)
  if not at or at + #term - 1 > last then
    return
  end
  local final = at + #term - 1
  marking.add(marks, at, final)
  local from, to = words.trim(text, first, stem)
  if at <= from and (final == last or (final >= to and final <= stem)) then
    return scores.whole_name
  elseif at <= from and final == short then
    return scores.name_before_first_dot
  end
  points = at <= from and scores.name_start or points
  points = points + scores.covered_name * min(1, #term / (stem - from + 1)) - min(scores.latest_place, at - first)
  return points + (words.ends(text, final, last) and scores.word_end or 0)
end

return M
