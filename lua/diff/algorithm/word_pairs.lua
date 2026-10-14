local ffi = require("ffi")
local describe = require("diff.algorithm.token_costs").describe
local M = {}

local quoting_mismatch_factor = 0.25
local line_edge_bonus = 0.3
local same_level_bonus = 0.03
local same_quoting_bonus = 0.25
local same_call_bonus = 6
local spare_cells = 20000

local impossible, forbidden = -1e9, -2e9
local tie = 1e-9
local removal_starts, removal_ends, addition_starts, addition_ends = 1, 2, 4, 8

local function pair_score(pairing, old, new, before)
  local gain = new.weight * (old.quoted == new.quoted and 1 or quoting_mismatch_factor)
  if old.first and new.first or old.last and new.last then
    gain = gain + line_edge_bonus
  end
  if old.level >= 0 and old.level == new.level then
    gain = gain + same_level_bonus
  end
  local bond = (old.opens + old.closes) * pairing.stride + new.opens + new.closes
  if (old.opens + old.closes) * (new.opens + new.closes) == 0 or pairing.inside[bond] < impossible then
    return before + gain
  elseif old.opens > 0 and new.opens > 0 then
    pairing.entered[bond] = before + gain
  elseif old.closes > 0 and new.closes > 0 then
    return pairing.entered[bond] + pairing.inside[bond] + gain
  end
  return impossible
end

local lanes, lanes_size = nil, 0

local function reserve_lanes(width)
  if width > lanes_size then
    lanes_size = width + 256
    lanes = {}
    for lane = 1, 5 do
      lanes[lane] = ffi.new("double[?]", lanes_size)
    end
  end
  return lanes[1], lanes[2], lanes[3], lanes[4], lanes[5]
end

local function score_additions(kept, best, new, width, steps)
  local added = impossible
  best[0] = kept[0]
  for x = 1, width do
    local started, step = kept[x - 1] - new[x].cut, 0
    if started > added + tie then
      added, step = started, addition_starts
    end
    best[x] = kept[x]
    local ended = added - new[x + 1].cut
    if ended >= best[x] - tie then
      best[x], step = ended, step + addition_ends
    end
    if steps then
      steps[x] = steps[x] + step
    end
  end
end

local function fill(pairing, old_enclosure, new_enclosure, steps)
  local old, new = pairing.old + old_enclosure.open, pairing.new + new_enclosure.open
  local height = old_enclosure.close - old_enclosure.open - 1
  local width = new_enclosure.close - new_enclosure.open - 1
  local kept, kept_above, best, best_above, removed = reserve_lanes(width + 1)
  for x = 0, width do
    kept_above[x], removed[x] = impossible, impossible
  end
  kept_above[0] = 0
  score_additions(kept_above, best_above, new, width, steps)
  for y = 1, height do
    local token, row_steps = old[y], steps and steps + y * (width + 1)
    kept[0] = impossible
    for x = 1, width do
      kept[x] = token.id == new[x].id and pair_score(pairing, token, new[x], best_above[x - 1]) or impossible
    end
    local cut_before, cut_after = token.cut, old[y + 1].cut
    for x = 0, width do
      local started, step = kept_above[x] - cut_before, 0
      if started > removed[x] + tie then
        removed[x], step = started, removal_starts
      end
      if removed[x] - cut_after >= kept[x] - tie then
        kept[x], step = removed[x] - cut_after, step + removal_ends
      end
      if steps then
        row_steps[x] = step
      end
    end
    score_additions(kept, best, new, width, row_steps)
    kept, kept_above, best, best_above = kept_above, kept, best_above, best
  end
  return best_above[width]
end

local function before_addition(steps, row, x)
  if steps[row + x] < addition_ends then
    return x
  end
  while steps[row + x] % addition_ends < addition_starts do
    x = x - 1
  end
  return x - 1
end

local function before_removal(steps, stride, y, x)
  if steps[y * stride + x] % addition_starts < removal_ends then
    return y
  end
  while steps[y * stride + x] % removal_ends < removal_starts do
    y = y - 1
  end
  return y - 1
end

local function trace(pairing, old_enclosure, new_enclosure)
  local old_open, new_open = old_enclosure.open, new_enclosure.open
  local y, x = old_enclosure.close - old_open - 1, new_enclosure.close - new_open - 1
  local stride = x + 1
  local steps = ffi.new("uint8_t[?]", (y + 1) * stride)
  fill(pairing, old_enclosure, new_enclosure, steps)
  while y > 0 or x > 0 do
    x = before_addition(steps, y * stride, x)
    y = before_removal(steps, stride, y, x)
    if y > 0 and x > 0 then
      local i, j = old_open + y, new_open + x
      local left, right = pairing.old[i].closes, pairing.new[j].closes
      pairing.partner[i] = j
      if left > 0 and right > 0 and pairing.inside[left * pairing.stride + right] >= impossible then
        local old_inner, new_inner = pairing.old_enclosures[left], pairing.new_enclosures[right]
        pairing.partner[old_inner.open] = new_inner.open
        trace(pairing, old_inner, new_inner)
        y, x = old_inner.open - old_open, new_inner.open - new_open
      end
      y, x = y - 1, x - 1
    end
  end
end

local function bond_bonus(pairing, old_pair, new_pair)
  if old_pair.called and old_pair.called == new_pair.called then
    return same_call_bonus
  end
  return pairing.old[old_pair.open].quoted == pairing.new[new_pair.open].quoted and same_quoting_bonus or 0
end

local function score_insides(pairing, cells)
  local old, new, inside = pairing.old, pairing.new, pairing.inside
  for left, old_pair in ipairs(pairing.old_enclosures) do
    for right, new_pair in ipairs(pairing.new_enclosures) do
      local bond = left * pairing.stride + right
      inside[bond] = forbidden
      if old[old_pair.open].id == new[new_pair.open].id then
        cells = cells - (old_pair.close - old_pair.open) * (new_pair.close - new_pair.open)
        if cells > 0 then
          inside[bond] = bond_bonus(pairing, old_pair, new_pair) + fill(pairing, old_pair, new_pair)
        end
      end
    end
  end
end

local function same_words(old, new)
  if #old ~= #new then
    return false
  end
  for index = 1, #old do
    if old[index].id ~= new[index].id then
      return false
    end
  end
  return true
end

function M.find(old_tokens, new_tokens)
  local partner = {}
  if same_words(old_tokens, new_tokens) then
    for index = 1, #old_tokens do
      partner[index] = index
    end
    return partner
  end
  local old, old_enclosures = describe(old_tokens)
  local new, new_enclosures = describe(new_tokens)
  local stride = #new_enclosures + 1
  local bonds = (#old_enclosures + 1) * stride
  local pairing = {
    old = old, new = new, old_enclosures = old_enclosures, new_enclosures = new_enclosures,
    stride = stride, entered = ffi.new("double[?]", bonds), inside = ffi.new("double[?]", bonds), partner = partner,
  }
  score_insides(pairing, 2 * #old_tokens * #new_tokens + spare_cells)
  trace(pairing, { open = 0, close = #old_tokens + 1 }, { open = 0, close = #new_tokens + 1 })
  return partner
end

return M
