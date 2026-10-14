local brackets = require("diff.algorithm.brackets")
local M = {}

local max_distance = 4

local function is_blank(line)
  return not line:find("%S")
end

local function indent(line)
  return #line:match("^%s*")
end

local function wholeness(lines, first, last)
  local depth, lowest = brackets.nesting(lines, first, last)
  if depth ~= 0 or lowest < 0 then
    return 0
  end
  local score = is_blank(lines[first]) and 1 or 2
  while first < last and is_blank(lines[first]) do
    first = first + 1
  end
  while last > first and is_blank(lines[last]) do
    last = last - 1
  end
  if indent(lines[first]) == indent(lines[last]) then
    score = score + 2
  end
  if first == 1 or is_blank(lines[first - 1]) or indent(lines[first - 1]) < indent(lines[first]) then
    score = score + 1
  end
  return score
end

local function edges(step)
  if step == 1 then
    return "first", "last"
  end
  return "last", "first"
end

local function can_slide(block, distance, step)
  local leaving, entering = edges(step)
  local text
  for _, side in ipairs({ "old", "new" }) do
    local place = block[side]
    local items = place.region.items[side]
    local gone, come = items[place[leaving] + distance], items[place[entering] + distance + step]
    text = text or gone.text
    if not come or come.used or gone.text ~= text or come.text ~= text then
      return false
    end
  end
  return true
end

local function reach(block, step)
  local limit = math.min(max_distance, block.old.last - block.old.first, block.new.last - block.new.first)
  local distance = 0
  while distance < limit and can_slide(block, distance * step, step) do
    distance = distance + 1
  end
  return distance
end

local function best_distance(block)
  local old = block.old
  local lines = old.region.old
  local best, chosen = wholeness(lines, old.first, old.last), 0
  for distance = -reach(block, -1), reach(block, 1) do
    local score = wholeness(lines, old.first + distance, old.last + distance)
    if score > best then
      best, chosen = score, distance
    end
  end
  return chosen
end

local function slide(block, step)
  local leaving, entering = edges(step)
  local line_pair = {}
  for index, side in ipairs({ "old", "new" }) do
    local place = block[side]
    local items = place.region.items[side]
    items[place[leaving]].used = nil
    place.first, place.last = place.first + step, place.last + step
    items[place[entering]].used = block
    line_pair[index] = items[place[entering]].lnum
  end
  table.remove(block.pairs, step == 1 and 1 or #block.pairs)
  table.insert(block.pairs, step == 1 and #block.pairs + 1 or 1, line_pair)
end

function M.shift(search)
  for _, block in ipairs(search.blocks) do
    search.pause()
    local distance = best_distance(block)
    for _ = 1, math.abs(distance) do
      slide(block, distance > 0 and 1 or -1)
    end
  end
end

return M
