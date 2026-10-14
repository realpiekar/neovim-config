local blocks = require("diff.algorithm.moved.blocks")
local grow = require("diff.algorithm.moved.grow").grow
local in_place = require("diff.algorithm.moved.in_place")
local information = require("diff.algorithm.moved.information")
local regions = require("diff.algorithm.moved.regions")
local seeds = require("diff.algorithm.moved.seeds")
local shift = require("diff.algorithm.moved.shift").shift
local similar = require("diff.algorithm.moved.similar")
local M = {}

local max_cells = 20000000

local function append_items(list, items)
  for _, item in ipairs(items) do
    list[#list + 1] = item
    item.position = #list
  end
end

local function start_search(all_regions, pause)
  local search = {
    regions = all_regions, removed = {}, added = {}, blocks = {}, budget = { cells = max_cells }, pause = pause,
  }
  for _, region in ipairs(all_regions) do
    regions.read(region)
    regions.compare(region, search.budget)
    pause()
    append_items(search.removed, region.items.old)
    append_items(search.added, region.items.new)
  end
  search.known = information.measure(all_regions, search.removed, search.added, pause)
  return search
end

local function compare_without_seeds(search, found)
  local compared = {}
  for _, seed in ipairs(found) do
    for _, region in ipairs({ search.removed[seed.from].region, search.added[seed.to].region }) do
      if not compared[region] then
        compared[region] = true
        regions.compare(region, search.budget)
        search.pause()
      end
    end
  end
end

local function take_seed(search, seed)
  local count = seeds.count_unused(search, seed)
  if count == 0 then
    return
  end
  local old_rows, new_rows = seeds.surroundings(search, seed, count)
  local needed = information.needed_bits(search.known, search.removed[seed.from], search.added[seed.to])
  blocks.take(search, old_rows, new_rows, needed)
  count = seeds.count_unused(search, seed)
  if count > 0 then
    local last = count - 1
    blocks.take(search, { first = seed.from, last = seed.from + last }, { first = seed.to, last = seed.to + last }, 0)
  end
end

local function take_seeds(search)
  local found = seeds.find(search)
  compare_without_seeds(search, found)
  table.sort(found, function(a, b)
    return a.bits > b.bits or a.bits == b.bits and a.from < b.from
  end)
  for _, seed in ipairs(found) do
    search.pause()
    take_seed(search, seed)
  end
end

local function take_similar(search)
  local tried = {}
  while similar.take_once(search, tried) do
  end
end

local function keep_only_used_seeds(search)
  regions.keep_only_used_seeds(search.removed)
  regions.keep_only_used_seeds(search.added)
end

local function describe(place, side)
  local item = place.region.items[side][place.first]
  return { path = item.path, lnum = item.lnum, count = place.last - place.first + 1 }
end

function M.find(all_regions, pause)
  local search = start_search(all_regions, pause or function() end)
  take_seeds(search)
  keep_only_used_seeds(search)
  in_place.settle(search)
  take_similar(search)
  keep_only_used_seeds(search)
  grow(search)
  shift(search)
  return vim.tbl_map(function(block)
    return {
      base = describe(block.old, "old"), target = describe(block.new, "new"), pairs = block.pairs, words = block.words,
    }
  end, blocks.join_neighbours(search.blocks))
end

return M
