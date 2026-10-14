local tokens = require("diff.algorithm.tokens")
local blocks = require("diff.algorithm.moved.blocks")
local information = require("diff.algorithm.moved.information")
local continues = require("diff.algorithm.moved.regions").continues
local M = {}

local min_word_length = 3
local full_word_length = 12
local max_places = 12
local max_attempts = 3

local function free_segments(items)
  local segments, segment = {}, nil
  for position, item in ipairs(items) do
    if item.used or item.share or item.settled then
      segment = nil
    elseif segment and continues(items, position - 1) then
      segment.last = position
    else
      segment = { first = position, last = position }
      segments[#segments + 1] = segment
    end
  end
  return segments
end

local function distinct_words(items, segment)
  local words, seen = {}, {}
  for position = segment.first, segment.last do
    for word in tokens.words(items[position].text) do
      if #word >= min_word_length and not seen[word] then
        seen[word] = true
        words[#words + 1] = word
      end
    end
  end
  return words
end

local function index_segments(items)
  local places = {}
  for _, segment in ipairs(free_segments(items)) do
    for _, word in ipairs(distinct_words(items, segment)) do
      places[word] = places[word] or {}
      table.insert(places[word], segment)
    end
  end
  return places
end

local function rank_places(words, places)
  local scores, ranked = {}, {}
  for _, word in ipairs(words) do
    local found = places[word] or {}
    if #found <= max_places then
      for _, place in ipairs(found) do
        if not scores[place] then
          ranked[#ranked + 1] = place
        end
        scores[place] = (scores[place] or 0) + math.min(#word, full_word_length) / #found
      end
    end
  end
  table.sort(ranked, function(a, b)
    return scores[a] > scores[b] or scores[a] == scores[b] and a.first < b.first
  end)
  return ranked
end

local function try_place(search, segment, place, tried)
  local attempt = table.concat({ segment.first, segment.last, place.first, place.last }, " ")
  if place.done or tried[attempt] then
    return false
  end
  tried[attempt] = true
  local needed = information.needed_bits(search.known, search.removed[segment.first], search.added[place.first])
  place.done = blocks.take(search, segment, place, needed)
  return place.done
end

function M.take_once(search, tried)
  local places = index_segments(search.added)
  local found = false
  for _, segment in ipairs(free_segments(search.removed)) do
    search.pause()
    local ranked = rank_places(distinct_words(search.removed, segment), places)
    for index = 1, math.min(#ranked, max_attempts) do
      if try_place(search, segment, ranked[index], tried) then
        found = true
        break
      end
    end
  end
  return found
end

return M
