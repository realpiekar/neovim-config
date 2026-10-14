local align = require("diff.algorithm.align")
local brackets = require("diff.algorithm.brackets")
local blocks = require("diff.algorithm.moved.blocks")
local regions = require("diff.algorithm.moved.regions")
local M = {}

local sides = { "old", "new" }
local after, before = 1, -1
local max_rounds = 3
local max_closing_distance = 4
local max_compared_lines = 600

local function adjacent_identical(block, step)
  local found, old, new = {}, block.old, block.new
  local old_edge = step == after and old.last or old.first
  local new_edge = step == after and new.last or new.first
  while true do
    local distance = step * (#found + 1)
    local left, right = old.region.items.old[old_edge + distance], new.region.items.new[new_edge + distance]
    if not left or not right or left.used or right.used or left.text ~= right.text then
      break
    end
    found[#found + 1] = { old = left, new = right }
  end
  while step == before and #found > 0 and brackets.only_closes(found[#found].old.text) do
    found[#found] = nil
  end
  return found
end

local function same_closing_item(item, place)
  for row = place.last + 1, math.min(place.last + max_closing_distance, #place.region.new) do
    local other = place.region.items.new[row]
    if other.used then
      return nil
    elseif item.text ~= "" and item.text == other.text and brackets.only_closes(item.text) then
      return other
    end
  end
end

local function missing_closer(block)
  local old = block.old
  if brackets.nesting(old.region.old, old.first, old.last) <= 0 then
    return {}
  end
  for row = old.last + 1, math.min(old.last + max_closing_distance, #old.region.old) do
    local item = old.region.items.old[row]
    if item.used then
      return {}
    end
    local other = same_closing_item(item, block.new)
    if other then
      return { { old = item, new = other } }
    end
  end
  return {}
end

local function set_seeds(line_pairs, value)
  for _, line_pair in ipairs(line_pairs) do
    line_pair.old.seed, line_pair.new.seed = value, value
  end
end

local function is_matched(line_pair)
  local old, new = line_pair.old, line_pair.new
  return old.settled or old.share or new.settled or new.share
end

local function has_text(line_pair)
  return line_pair.old.text ~= ""
end

local function claim(line_pairs, budget)
  if not vim.iter(line_pairs):any(is_matched) then
    set_seeds(line_pairs, true)
    return true
  end
  local one, two = line_pairs[1].old.region, line_pairs[1].new.region
  if budget.cells < align.max_cells or #one.old + #one.new + #two.old + #two.new > max_compared_lines then
    return false
  end
  local compared = one == two and { one } or { one, two }
  local allowed = regions.count_unmatched(compared, budget) - (vim.iter(line_pairs):any(has_text) and 1 or 0)
  set_seeds(line_pairs, true)
  if regions.count_unmatched(compared, budget) > allowed then
    set_seeds(line_pairs, nil)
    regions.count_unmatched(compared, budget)
    return false
  end
  return true
end

local function extend(block, step, line_pairs)
  for _, ends in ipairs(line_pairs) do
    for _, side in ipairs(sides) do
      local place, row = block[side], ends[side].row
      if step == after then
        blocks.mark_whole_rows(block, side, place.last + 1, row - 1)
      end
      place.first, place.last = math.min(place.first, row), math.max(place.last, row)
      for used = place.first, place.last do
        local item = place.region.items[side][used]
        item.used, item.seed = block, true
      end
    end
    table.insert(block.pairs, step == after and #block.pairs + 1 or 1, { ends.old.lnum, ends.new.lnum })
  end
end

local function grow_once(block, step, budget)
  local line_pairs = adjacent_identical(block, step)
  if #line_pairs == 0 and step == after then
    line_pairs = missing_closer(block)
  end
  if #line_pairs > 0 and claim(line_pairs, budget) then
    extend(block, step, line_pairs)
    return true
  end
  local may_split = #line_pairs > 1 and (step == after or not brackets.only_closes(line_pairs[1].old.text))
  local nearest = { line_pairs[1] }
  if may_split and claim(nearest, budget) then
    extend(block, step, nearest)
    return true
  end
  return false
end

function M.grow(search)
  for _, block in ipairs(search.blocks) do
    for _, step in ipairs({ after, before }) do
      for _ = 1, max_rounds do
        search.pause()
        if not grow_once(block, step, search.budget) then
          break
        end
      end
    end
  end
end

return M
