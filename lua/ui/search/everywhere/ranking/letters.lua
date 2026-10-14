local marking = require("ui.search.everywhere.ranking.marks")
local scores = require("ui.search.everywhere.ranking.scores")
local words = require("ui.search.everywhere.ranking.words")
local byte, min = string.byte, math.min
local starts_word = words.starts
local M = {}

local shortest_for_name, shortest_for_path = 2, 3
local inner_letter_quality, least_path_quality = 0.5, 0.7
local ways = {
  { by_words = false, adjacent_first = true }, { by_words = true, adjacent_first = true },
  { by_words = true, adjacent_first = false },
}

local function next_start(code, text, lower, from, first, last)
  for at = from, last do
    if byte(lower, at) == code and starts_word(text, at, first) then
      return at
    end
  end
end

local function next_code(code, lower, from, last)
  for at = from, last do
    if byte(lower, at) == code then
      return at
    end
  end
end

local function same_word(text, from, to, first)
  for at = from + 1, to do
    if words.is_separator(byte(text, at)) or starts_word(text, at, first) then
      return false
    end
  end
  return true
end

local function align(term, text, lower, first, last, way, marks)
  local at, good, groups, scattered = first - 1, 0, 0, false
  for index = 1, #term do
    local code, previous = byte(term, index), at
    if way.adjacent_first and index > 1 and at < last and byte(lower, at + 1) == code then
      at, good = at + 1, good + 1
      groups = groups + (starts_word(text, at, first) and 1 or 0)
    else
      at = way.by_words and next_start(code, text, lower, previous + 1, first, last)
        or next_code(code, lower, previous + 1, last)
      if not at then
        return
      elseif starts_word(text, at, first) then
        good, groups = good + 1, groups + 1
      elseif index > 1 and same_word(text, previous, at, first) then
        good = good + inner_letter_quality
      else
        scattered = true
      end
    end
    marking.add(marks, at, at)
  end
  return good / #term, groups, scattered
end

local function best_alignment(term, text, lower, first, last, marks)
  local quality, groups, scattered, chosen
  for index = 1, #ways do
    if index == #ways and not scattered then
      break
    end
    local found = marks and {}
    local good, starts, spread = align(term, text, lower, first, last, ways[index], found)
    if good and (not quality or scattered and not spread or scattered == spread and good >= quality) then
      quality, groups, scattered, chosen = good, starts, spread, found
    elseif not quality then
      return
    end
  end
  if marks then
    marking.merge(marks, chosen)
  end
  return quality, groups, scattered
end

function M.name_points(term, text, lower, first, last, stem, marks)
  if #term < shortest_for_name then
    return
  end
  local quality, groups, scattered = best_alignment(term, text, lower, first, last, marks)
  if not quality then
    return
  elseif scattered then
    return scores.scattered + scores.scattered_quality * quality
  end
  local coverage = min(1, groups / words.count(text, first, stem)) + min(1, #term / (stem - first + 1))
  return scores.humps + scores.humps_quality * quality + scores.humps_coverage * coverage
end

function M.path_points(term, text, lower, marks)
  if #term < shortest_for_path then
    return
  end
  local quality, _, scattered = best_alignment(term, text, lower, 1, #text, marks)
  if quality and (quality > least_path_quality or not scattered) then
    return scores.spread_over_path * quality
  end
end

return M
