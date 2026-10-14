local folders = require("ui.search.everywhere.ranking.folders")
local holds = require("ui.search.everywhere.ranking.list").holds
local letters = require("ui.search.everywhere.ranking.letters")
local marking = require("ui.search.everywhere.ranking.marks")
local scores = require("ui.search.everywhere.ranking.scores")
local substring = require("ui.search.everywhere.ranking.substring")
local M = {}

local function name_points(term, needed, literal, list, index, marks)
  if not holds(list.name_letters[index], needed) then
    return
  end
  local text, lower = list.text[index], list.lower[index]
  local first, stem = list.first[index], list.stem[index]
  local points = substring.points(term, text, lower, first, #text, stem, list.short[index], marks)
  if points or literal then
    return points
  end
  return letters.name_points(term, text, lower, first, #text, stem, marks)
end

local function alias_points(term, list, index, marks)
  local start = list.folder[index]
  if not start then
    return
  end
  local last = list.first[index] - 2
  local points = substring.points(term, list.text[index], list.lower[index], start, last, last, last, marks)
  return points and points * scores.whole_folder_name / scores.whole_name
end

local function path_points(term, list, index, marks)
  local text, lower, first = list.text[index], list.lower[index], list.first[index]
  local above, place = folders.points(term.folder, text, lower, first - 2, marks)
  if above and term.base == "" then
    return above, false
  end
  local points = above and name_points(term.base, term.base_letters, term.literal, list, index, marks)
  if points then
    local adjacent = place + #term.folder == first - 1
    return (points + above) / 2 + (adjacent and scores.adjacent_folder or 0), points == scores.whole_name
  end
  return folders.points(term.text, text, lower, #text, marks), false
end

local function word_points(term, list, index, marks)
  local own = marks and {}
  local points = name_points(term.text, term.letters, term.literal, list, index, own)
  if points and term.repeated then
    points = math.min(points, scores.folder_word)
  end
  if #term.text > 1 and (not points or points < scores.word_start) then
    local others = marks and {}
    local above = alias_points(term.text, list, index, others)
      or folders.points(term.text, list.text[index], list.lower[index], list.first[index] - 2, others)
    if above and above > (points or 0) then
      points, own = above, others
    end
  end
  if points then
    marking.merge(marks, own)
  end
  return points, points == scores.whole_name or points == scores.whole_folder_name
end

function M.points(term, list, index, spread, marks)
  if not holds(list.letters[index], term.letters) then
    return
  end
  local measure = term.folder and path_points or word_points
  local points, whole = measure(term, list, index, marks)
  if not points and spread and not term.literal then
    return letters.path_points(term.text, list.text[index], list.lower[index], marks), false
  end
  return points, whole
end

return M
