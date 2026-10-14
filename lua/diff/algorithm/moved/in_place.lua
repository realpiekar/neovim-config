local brackets = require("diff.algorithm.brackets")
local tokens = require("diff.algorithm.tokens")
local blocks = require("diff.algorithm.moved.blocks")
local information = require("diff.algorithm.moved.information")
local regions = require("diff.algorithm.moved.regions")
local M = {}

local sides = { "old", "new" }
local max_closing_distance = 4
local base_weight = 0.5
local fixed_weight = 1e6

local function skip_leading_marks(region, run)
  local items = region.items.old
  while run.old.first < run.old.last and not tokens.has_word(region.old[run.old.first]) do
    repeat
      run.old.first = run.old.first + 1
    until items[run.old.first].partner
    run.new.first = items[run.old.first].partner
  end
end

local function same_closing_row(region, line, after)
  for row = after + 1, math.min(after + max_closing_distance, #region.new) do
    if region.items.new[row].used then
      return nil
    elseif tokens.squeeze(line) == tokens.squeeze(region.new[row]) then
      return row
    end
  end
end

local function add_closing_rows(region, run)
  local lines = region.old
  for row = run.old.last + 1, math.min(run.old.last + max_closing_distance, #lines) do
    if brackets.nesting(lines, run.old.first, run.old.last) <= 0 or region.items.old[row].used then
      return
    end
    local closes = lines[row]:find("%S") and not tokens.has_word(lines[row])
    local other = closes and same_closing_row(region, lines[row], run.new.last)
    if other then
      run.old.last, run.new.last = row, other
    end
  end
end

local function complete(region, run)
  skip_leading_marks(region, run)
  add_closing_rows(region, run)
  local depth, lowest = brackets.nesting(region.old, run.old.first, run.old.last)
  return depth == 0 and lowest == 0
end

local function any_used(items, first, last)
  for row = first, last do
    if items[row].used then
      return true
    end
  end
  return false
end

local function paired_runs(region, known)
  local runs, run = {}, nil
  for row, item in ipairs(region.items.old) do
    local partner = item.partner
    if item.used then
      run = nil
    elseif partner then
      if run and any_used(region.items.new, run.new.last + 1, partner - 1) then
        run = nil
      end
      if not run then
        run = { old = { first = row }, new = { first = partner, last = 0 }, weight = base_weight, bits = 0 }
        runs[#runs + 1] = run
      end
      run.old.last, run.new.last = row, math.max(run.new.last, partner)
      if item.text ~= "" then
        run.weight = run.weight + 1
        run.bits = run.bits + information.line_bits(known, item.text) * (item.share or 1)
      end
    end
  end
  return runs
end

local function in_place_units(region, known)
  local needed = information.needed_bits(known, region.items.old[1], region.items.new[1])
  local units = paired_runs(region, known)
  for _, unit in ipairs(units) do
    if unit.bits < needed or not complete(region, unit) then
      unit.weight = fixed_weight
    end
  end
  return units
end

local function block_unit(block)
  local place, weight = block.old, 0
  for row = place.first, place.last do
    weight = weight + (place.region.items.old[row].text ~= "" and 1 or 0)
  end
  return { block = block, weight = weight, old = place, new = block.new }
end

local function in_order(before, unit)
  return before.new.last < unit.new.first or not before.block and not unit.block
end

local function keep_heaviest_order(units)
  table.sort(units, function(a, b)
    return a.old.first < b.old.first
  end)
  local best
  for index, unit in ipairs(units) do
    unit.total = 0
    for before = 1, index - 1 do
      local other = units[before]
      if in_order(other, unit) and other.total > unit.total then
        unit.total, unit.after = other.total, other
      end
    end
    unit.total = unit.total + unit.weight
    if not best or unit.total > best.total then
      best = unit
    end
  end
  while best do
    best.stays, best = true, best.after
  end
end

local function each_item(region, unit, change)
  for _, side in ipairs(sides) do
    for row = unit[side].first, unit[side].last do
      change(region.items[side][row])
    end
  end
end

local function release(item)
  item.used = nil
end

local function unmatch(item)
  item.share, item.settled = nil, false
end

local function positions(items, rows)
  return { first = items[rows.first].position, last = items[rows.last].position }
end

local function move_smaller(search, region, region_blocks)
  local units = in_place_units(region, search.known)
  for _, block in ipairs(region_blocks) do
    units[#units + 1] = block_unit(block)
  end
  keep_heaviest_order(units)
  for _, unit in ipairs(units) do
    if unit.block and unit.stays then
      each_item(region, unit, release)
      unit.block.released = true
    end
  end
  for _, unit in ipairs(units) do
    if not unit.block and not unit.stays then
      each_item(region, unit, unmatch)
      blocks.take(search, positions(region.items.old, unit.old), positions(region.items.new, unit.new), 0)
    end
  end
end

local function group_by_region(all_blocks)
  local by_region = {}
  for _, block in ipairs(all_blocks) do
    local region = block.old.region
    if region == block.new.region then
      by_region[region] = by_region[region] or {}
      table.insert(by_region[region], block)
    end
  end
  return by_region
end

function M.settle(search)
  local by_region = group_by_region(search.blocks)
  for _, region in ipairs(search.regions) do
    if by_region[region] then
      search.pause()
      regions.compare(region, search.budget)
      move_smaller(search, region, by_region[region])
      regions.keep_only_used_seeds(region.items.old)
      regions.keep_only_used_seeds(region.items.new)
      regions.compare(region, search.budget)
    end
  end
  search.blocks = blocks.remaining(search.blocks)
end

return M
