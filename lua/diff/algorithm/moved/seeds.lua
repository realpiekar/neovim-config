local information = require("diff.algorithm.moved.information")
local continues = require("diff.algorithm.moved.regions").continues
local M = {}

local min_alphanumerics = 8
local max_candidates = 64
local settled_share = 0.62

local function is_open(item)
  return not item.settled and (item.share or 0) < settled_share
end

local function is_free(item)
  return not item.seed and is_open(item)
end

local function count_texts(items)
  local counts = {}
  for _, item in ipairs(items) do
    counts[item.text] = (counts[item.text] or 0) + 1
  end
  return counts
end

local function index_texts(items)
  local positions = {}
  for position, item in ipairs(items) do
    if item.alphanumerics >= min_alphanumerics then
      positions[item.text] = positions[item.text] or {}
      table.insert(positions[item.text], position)
    end
  end
  return positions
end

local function is_unique_pair(texts, old, new)
  return old.text == new.text and not (old.seed or new.seed or old.settled or new.settled)
    and texts.removed_counts[old.text] == 1 and #(texts.added_positions[old.text] or {}) == 1
end

local function joinable(texts, old, new)
  return old.text == new.text and is_free(old) and is_free(new) or is_unique_pair(texts, old, new)
end

local function measure_run(search, texts, from, to)
  local removed, added = search.removed, search.added
  local length, count, bits = 0, 0, 0
  repeat
    local old, new = removed[from + length], added[to + length]
    if not joinable(texts, old, new) then
      break
    end
    length = length + 1
    if old.text ~= "" then
      count, bits = length, bits + information.line_bits(search.known, old.text)
    end
  until not (continues(removed, from + length - 1) and continues(added, to + length - 1))
  return count, bits
end

local function longest_run(search, texts, from)
  local item = search.removed[from]
  local candidates = is_free(item) and texts.added_positions[item.text] or {}
  local seed = { from = from, count = 0 }
  for index = 1, math.min(#candidates, max_candidates) do
    local to = candidates[index]
    local count, bits = measure_run(search, texts, from, to)
    if count > seed.count and bits >= information.needed_bits(search.known, item, search.added[to]) then
      seed.to, seed.count, seed.bits = to, count, bits
    end
  end
  return seed
end

local function extend_back(search, texts, seed)
  local removed, added = search.removed, search.added
  while seed.from > 1 and seed.to > 1 and continues(removed, seed.from - 1) and continues(added, seed.to - 1)
    and is_unique_pair(texts, removed[seed.from - 1], added[seed.to - 1]) do
    seed.from, seed.to, seed.count = seed.from - 1, seed.to - 1, seed.count + 1
  end
end

function M.find(search)
  local texts = { removed_counts = count_texts(search.removed), added_positions = index_texts(search.added) }
  local seeds, from = {}, 1
  while from <= #search.removed do
    search.pause()
    local seed = longest_run(search, texts, from)
    from = from + math.max(seed.count, 1)
    if seed.count > 0 then
      extend_back(search, texts, seed)
      seeds[#seeds + 1] = seed
      for offset = 0, seed.count - 1 do
        search.removed[seed.from + offset].seed, search.added[seed.to + offset].seed = seed, seed
      end
    end
  end
  return seeds
end

local function may_surround(item, seed, before)
  if item.used or not is_open(item) then
    return false
  end
  local other = item.seed
  return not other or other == seed or (other.from < seed.from) == before and (other.to < seed.to) == before
end

local function surrounding(items, first, last, seed)
  while first > 1 and continues(items, first - 1) and may_surround(items[first - 1], seed, true) do
    first = first - 1
  end
  while last < #items and continues(items, last) and may_surround(items[last + 1], seed, false) do
    last = last + 1
  end
  return { first = first, last = last }
end

function M.count_unused(search, seed)
  local count = 0
  while count < seed.count and not search.removed[seed.from + count].used and not search.added[seed.to + count].used do
    count = count + 1
  end
  return count
end

function M.surroundings(search, seed, count)
  return surrounding(search.removed, seed.from, seed.from + count - 1, seed),
    surrounding(search.added, seed.to, seed.to + count - 1, seed)
end

return M
