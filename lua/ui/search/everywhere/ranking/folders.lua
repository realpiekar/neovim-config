local marking = require("ui.search.everywhere.ranking.marks")
local scores = require("ui.search.everywhere.ranking.scores")
local starts_word = require("ui.search.everywhere.ranking.words").starts
local byte, find = string.byte, string.find
local M = {}

local slash = byte("/")

local function place_points(term, text, lower, at, last)
  local final = at + #term - 1
  if at == 1 or byte(lower, at - 1) == slash then
    return (final == last or byte(lower, final + 1) == slash) and scores.folder_name or scores.folder_start
  end
  return starts_word(text, at, 1) and scores.folder_word or scores.inside_folder
end

function M.points(term, text, lower, last, marks)
  local best, place = nil, nil
  local at = find(lower, term, 1, true)
  while at and at + #term - 1 <= last do
    local points = place_points(term, text, lower, at, last)
    if not best or points >= best then
      best, place = points, at
    end
    at = find(lower, term, at + 1, true)
  end
  if not best then
    return
  end
  marking.add(marks, place, place + #term - 1)
  local above = find(lower, "/", place, true)
  return best + ((not above or above > last) and scores.last_folder or 0), place
end

return M
