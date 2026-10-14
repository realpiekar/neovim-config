local hunks = require("diff.algorithm.hunks")
local M = {}

local sides = { "old", "new" }

local function read_items(region, side)
  local path, start = region[side .. "_path"], region[side .. "_start"]
  local items = {}
  for row, raw in ipairs(region[side]) do
    local text = vim.trim(raw)
    items[row] = {
      path = path, lnum = start + row - 1, raw = raw, text = text,
      alphanumerics = select(2, text:gsub("%w", "")), region = region, row = row,
    }
  end
  return items
end

function M.read(region)
  region.items = { old = read_items(region, "old"), new = read_items(region, "new") }
end

local function release_items(items)
  local taken = {}
  for row, item in ipairs(items) do
    taken[row] = item.seed ~= nil or nil
    item.share, item.settled = nil, true
  end
  return taken
end

local function mark_changed(region, hunk, side, first, count)
  local words = hunk.words
  for row = first, first + count - 1 do
    local item = region.items[side][row]
    item.settled = false
    item.share = words and words.kept[side][row - words.offset[side]] and hunk.share or nil
  end
end

function M.compare(region, budget)
  local old_items = region.items.old
  local taken = { old = release_items(old_items), new = release_items(region.items.new) }
  local old_row, new_row = 1, 1
  local function pair_equal(stop)
    while old_row < stop do
      old_items[old_row].partner = new_row
      old_row, new_row = old_row + 1, new_row + 1
    end
  end
  for _, hunk in ipairs(hunks.find(region.old, region.new, taken, true, budget)) do
    local old_first, old_count, new_first, new_count = hunk[1], hunk[2], hunk[3], hunk[4]
    pair_equal(old_count == 0 and old_first + 1 or old_first)
    mark_changed(region, hunk, "old", old_first, old_count)
    mark_changed(region, hunk, "new", new_first, new_count)
    for row = old_first, old_first + old_count - 1 do
      old_items[row].partner = old_items[row].share and new_first + math.min(row - old_first, new_count - 1)
    end
    old_row, new_row = old_row + old_count, new_row + new_count
  end
  pair_equal(#region.old + 1)
end

function M.count_unmatched(regions, budget)
  local total = 0
  for _, region in ipairs(regions) do
    M.compare(region, budget)
    for _, side in ipairs(sides) do
      for _, item in ipairs(region.items[side]) do
        if not (item.settled or item.share or item.seed or item.text == "") then
          total = total + 1
        end
      end
    end
  end
  return total
end

function M.keep_only_used_seeds(items)
  for _, item in ipairs(items) do
    item.seed = item.used and true or nil
  end
end

function M.continues(list, position)
  local item, next_item = list[position], list[position + 1]
  return next_item and next_item.path == item.path and next_item.lnum == item.lnum + 1
end

return M
