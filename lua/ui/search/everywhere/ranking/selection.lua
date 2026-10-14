local highest = require("ui.search.everywhere.ranking.scores").highest
local floor, min = math.floor, math.min
local M = {}

local function cutoff(last, count, key_of)
  local buckets = {}
  for key = 0, highest do
    buckets[key] = 0
  end
  for index = 1, last do
    local key = key_of(index)
    if key then
      buckets[key] = buckets[key] + 1
    end
  end
  local held = 0
  for key = highest, 1, -1 do
    if held + buckets[key] >= count then
      return key, held
    end
    held = held + buckets[key]
  end
  return 0, held
end

local function contenders(list, points, count)
  local text = list.text
  local lowest, above = cutoff(list.count, count, function(index)
    return points[index] and floor(points[index])
  end)
  local function shortness(index)
    return points[index] and floor(points[index]) == lowest and highest - min(highest, #text[index])
  end
  local short_enough = cutoff(list.count, count - above, shortness)
  local chosen = {}
  for index = 1, list.count do
    if points[index] and (floor(points[index]) > lowest or (shortness(index) or -1) >= short_enough) then
      chosen[#chosen + 1] = index
    end
  end
  return chosen
end

function M.best(list, points, count)
  local text, chosen = list.text, contenders(list, points, count)
  table.sort(chosen, function(a, b)
    if points[a] ~= points[b] then
      return points[a] > points[b]
    elseif #text[a] ~= #text[b] then
      return #text[a] < #text[b]
    end
    return text[a] < text[b]
  end)
  return vim.list_slice(chosen, 1, count)
end

return M
