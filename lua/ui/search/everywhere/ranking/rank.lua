local match = require("ui.search.everywhere.ranking.match")
local scores = require("ui.search.everywhere.ranking.scores")
local selection = require("ui.search.everywhere.ranking.selection")
local find = string.find
local M = {}

local most_results, enough_results = 1000, 30
local less_wanted = { "test", "docs/", "example", "node_modules/", "vendor/" }

local function fits_edges(term, lower, first)
  local size = #term.text
  local starts = lower:sub(1, size) == term.text or lower:sub(first, first + size - 1) == term.text
  return (not term.head or starts) and (not term.tail or lower:sub(-size) == term.text)
end

local function term_points(term, list, index, spread, marks)
  if term.negated or term.head or term.tail then
    local lower = list.lower[index]
    local found = find(lower, term.text, 1, true) and fits_edges(term, lower, list.first[index])
    if term.negated then
      return not found and 0 or nil, false
    elseif not found then
      return
    end
  end
  return match.points(term, list, index, spread, marks)
end

local function group_points(term, list, index, spread, marks)
  local points, whole = term_points(term, list, index, spread, marks)
  if term.other then
    local others, all = group_points(term.other, list, index, spread, marks)
    if others and others > (points or 0) then
      return others, all
    end
  end
  return points, whole
end

local function spells_name(spelled, list, index)
  local name = list.lower[index]:sub(list.first[index], list.stem[index])
  return name:gsub("[^%w\128-\255]", "") == spelled
end

local function points_of(query, list, index, spread)
  local sum, count, whole, in_name = 0, 0, false, true
  for position = 1, #query.terms do
    local term = query.terms[position]
    local points, all = group_points(term, list, index, spread)
    if not points then
      return
    elseif not term.negated then
      sum, count = sum + points, count + 1
      whole, in_name = whole or all, in_name and points >= scores.word_start
    end
  end
  if count == 0 then
    return scores.anything
  elseif not whole and in_name and query.spelled and spells_name(query.spelled, list, index) then
    return scores.spelled_name
  end
  return sum / count + (whole and scores.whole_match or 0)
end

local function unwanted(terms)
  return vim.tbl_filter(function(part)
    return not vim.iter(terms):any(function(term)
      return find(part, term.text, 1, true) or find(term.text, part, 1, true)
    end)
  end, less_wanted)
end

local function penalty(lower, skipped)
  local sum = 0
  for index = 1, #skipped do
    sum = sum + (find(lower, skipped[index], 1, true) and scores.less_wanted or 0)
  end
  return sum
end

local function measure_all(list, query, bonus, spread)
  local text, lower, skipped = list.text, list.lower, unwanted(query.terms)
  local points, found = {}, 0
  for index = 1, list.count do
    local value = points_of(query, list, index, spread)
    if value then
      points[index] = math.max(0, value + penalty(lower[index], skipped) + (bonus[text[index]] or 0))
      found = found + 1
    else
      points[index] = false
    end
  end
  return points, found
end

function M.search(list, query, bonus)
  local points, found = measure_all(list, query, bonus or {}, false)
  if found < enough_results then
    points = measure_all(list, query, bonus or {}, true)
  end
  return selection.best(list, points, most_results)
end

function M.filter(list, query)
  return #query.terms > 0 and M.search(list, query) or vim.fn.range(1, list.count)
end

function M.marks(query, list, index)
  local marks = {}
  for _, term in ipairs(query.terms) do
    if not term.negated then
      group_points(term, list, index, true, marks)
    end
  end
  return marks
end

return M
