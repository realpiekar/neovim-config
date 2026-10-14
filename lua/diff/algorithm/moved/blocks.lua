local align = require("diff.algorithm.align").align
local information = require("diff.algorithm.moved.information")
local M = {}

local sides = { "old", "new" }
local change_kinds = { old = "removed", new = "added" }
local min_kept_part = 0.55
local min_joined_gap = 3

local function raw_text(items, rows)
  local lines = {}
  for position = rows.first, rows.last do
    lines[#lines + 1] = items[position].raw
  end
  return { lines = lines }
end

local function blank(line, span)
  return line:sub(1, span.from) .. (" "):rep(span.to - span.from) .. line:sub(span.to + 1)
end

local function measure_gain(group, search, offsets)
  local total, kept = 0, 0
  for side, items in pairs({ old = search.removed, new = search.added }) do
    local offset, unchanged = offsets[side], {}
    for _, span in ipairs(group.words[side]) do
      unchanged[span.row] = blank(unchanged[span.row] or items[offset + span.row].raw, span)
    end
    for row = group[side].first, group[side].last do
      local bits = information.line_bits(search.known, items[offset + row].text)
      total = total + bits
      kept = kept + (unchanged[row] and information.line_bits(search.known, unchanged[row]) or bits)
    end
  end
  return (kept - min_kept_part * total) / (2 - 2 * min_kept_part)
end

local function missing_lines(previous, group)
  return math.max(group.old.first - previous.old.last, group.new.first - previous.new.last) - 1
end

local function contiguous_runs(groups)
  local runs, run, previous = {}, nil, nil
  for _, group in ipairs(groups) do
    local missing = previous and missing_lines(previous, group) or 0
    if not run or missing > 0 then
      run = { gain = 0, balance = 0, lines = 0, missing = missing, groups = {} }
      runs[#runs + 1] = run
    end
    table.insert(run.groups, group)
    run.gain, run.balance = run.gain + math.max(group.gain, 0), run.balance + group.gain
    run.lines = run.lines + group.old.last - group.old.first + 1
    previous = group
  end
  return runs
end

local function best_chains(groups)
  local chains, chain = {}, nil
  for _, run in ipairs(contiguous_runs(groups)) do
    if not chain or chain.sum <= 0 or run.missing > math.max(min_joined_gap, chain.lines / 2) then
      chain = { gain = 0, sum = 0, lines = 0, groups = {}, tail = {} }
      chains[#chains + 1] = chain
    end
    chain.sum = chain.sum + (run.balance < 0 and run.balance or run.gain)
    chain.lines = chain.lines + run.lines
    vim.list_extend(chain.tail, run.groups)
    if chain.sum >= chain.gain then
      vim.list_extend(chain.groups, chain.tail)
      chain.gain, chain.tail = chain.sum, {}
    end
  end
  return chains
end

function M.mark_whole_rows(block, side, first, last)
  local place = block[side]
  for row = first, last do
    local item = place.region.items[side][row]
    if item.text ~= "" then
      table.insert(block.words[side], {
        lnum = item.lnum, from = #item.raw:match("^%s*"), to = #item.raw, kind = change_kinds[side],
      })
    end
  end
end

local function claim_place(block, side, items, first, last)
  block[side] = { region = items[first].region, first = items[first].row, last = items[last].row }
  for position = first, last do
    items[position].used = block
  end
end

local function add_words(block, side, group, items, offset)
  for _, span in ipairs(group.words[side]) do
    span.lnum = items[offset + span.row].lnum
    table.insert(block.words[side], span)
  end
end

local function add_line_pairs(block, group, search, offsets)
  local old, new = group.old, group.new
  for offset = 0, math.max(old.last - old.first, new.last - new.first) do
    table.insert(block.pairs, {
      search.removed[offsets.old + math.min(old.first + offset, old.last)].lnum,
      search.added[offsets.new + math.min(new.first + offset, new.last)].lnum,
    })
  end
end

local function make_block(search, offsets, groups)
  local block = { pairs = {}, words = { old = {}, new = {} } }
  local items = { old = search.removed, new = search.added }
  for _, side in ipairs(sides) do
    local offset = offsets[side]
    claim_place(block, side, items[side], offset + groups[1][side].first, offset + groups[#groups][side].last)
    local row_offset = items[side][offset + 1].row - 1
    local previous
    for _, group in ipairs(groups) do
      if previous then
        M.mark_whole_rows(block, side, row_offset + previous[side].last + 1, row_offset + group[side].first - 1)
      end
      add_words(block, side, group, items[side], offset)
      previous = group
    end
  end
  for _, group in ipairs(groups) do
    add_line_pairs(block, group, search, offsets)
  end
  return block
end

function M.take(search, old_rows, new_rows, needed_bits)
  local groups = align(raw_text(search.removed, old_rows), raw_text(search.added, new_rows), search.budget)
  local offsets = { old = old_rows.first - 1, new = new_rows.first - 1 }
  for _, group in ipairs(groups) do
    group.gain = measure_gain(group, search, offsets)
  end
  local taken = false
  for _, chain in ipairs(best_chains(groups)) do
    if chain.gain > 0 and chain.gain >= needed_bits then
      table.insert(search.blocks, make_block(search, offsets, chain.groups))
      taken = true
    end
  end
  return taken
end

function M.remaining(blocks)
  return vim.tbl_filter(function(block)
    return not block.released
  end, blocks)
end

local function neighbour(block)
  local old = block.old.region.items.old[block.old.last + 1]
  local new = block.new.region.items.new[block.new.last + 1]
  local other = old and new and old.used
  if other and other == new.used and other.old.first == old.row and other.new.first == new.row then
    return other
  end
end

local function absorb(block, other)
  for _, side in ipairs(sides) do
    local place = other[side]
    for row = place.first, place.last do
      place.region.items[side][row].used = block
    end
    block[side].last = place.last
    vim.list_extend(block.words[side], other.words[side])
  end
  vim.list_extend(block.pairs, other.pairs)
  other.released = true
end

function M.join_neighbours(blocks)
  for _, block in ipairs(blocks) do
    local other = not block.released and neighbour(block)
    while other do
      absorb(block, other)
      other = neighbour(block)
    end
  end
  return M.remaining(blocks)
end

return M
