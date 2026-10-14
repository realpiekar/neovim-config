local ffi = require("ffi")
local brackets = require("diff.algorithm.brackets")
local squeeze = require("diff.algorithm.tokens").squeeze
local M = {}

local edge_start_cost, inner_start_cost = 0.1, 0.9
local edge_stop_cost, inner_stop_cost = 0.1, 0.6
local line_break_cost = 0.4
local line_skip_cost = 0.8
local same_line_bonus = 1
local min_shared_weight = 0.4

local impossible = -1e9
local skip_old, skip_new, pair, along = 1, 2, 3, 4

local token_infos = ffi.typeof("struct { int32_t id; uint8_t first, last; }[?]")

local rows, row_size = {}, 0
local steps, steps_size = nil, 0

local function reserve(height, width)
  if width > row_size then
    row_size = width + 256
    for index = 1, 4 do
      rows[index] = ffi.new("double[?]", row_size)
    end
  end
  if height * width > steps_size then
    steps_size = height * width
    steps = ffi.new("uint8_t[?]", steps_size)
  end
  return rows[1], rows[2], rows[3], rows[4]
end

local function describe(tokens)
  local infos = token_infos(#tokens + 1)
  for index, token in ipairs(tokens) do
    local info = infos[index]
    info.id, info.first, info.last = token.id, token.first and 1 or 0, token.last and 1 or 0
  end
  return infos
end

local function fill_steps(old, new, squeezed)
  local stride = #new + 1
  local best, best_above, run, run_above = reserve(#old + 1, stride)
  local infos = describe(new)
  for j = 0, #new do
    best_above[j], run_above[j] = 0, impossible
  end
  for i = 1, #old do
    local token, row = old[i], i * stride
    local id, first, last, weight = token.id, token.first and 1 or 0, token.last and 1 or 0, token.weight
    local skip_old_cost, skip_new_cost = first == 1 and line_skip_cost or 0, last == 0 and line_skip_cost or 0
    best[0], run[0] = 0, impossible
    for j = 1, #new do
      local info = infos[j]
      local score, step = best_above[j] - (info.last == 0 and skip_old_cost or 0), skip_old
      local skipped = best[j - 1] - (info.first == 1 and skip_new_cost or 0)
      if skipped >= score then
        score, step = skipped, skip_new
      end
      run[j] = impossible
      if info.id == id then
        local fresh = best_above[j - 1] - (first == 1 and info.first == 1 and edge_start_cost or inner_start_cost)
        local continued = run_above[j - 1] - (first == info.first and 0 or line_break_cost)
        local continues = continued >= fresh
        local value = weight + (continues and continued or fresh)
        if continues and last == 1 and info.last == 1 and squeezed.old[token.row] == squeezed.new[new[j].row] then
          value = value + same_line_bonus
        end
        run[j] = value
        local ended = value - (last == 1 and info.last == 1 and edge_stop_cost or inner_stop_cost)
        if ended > score then
          score, step = ended, pair
        end
        if continues then
          step = step + along
        end
      end
      best[j] = score
      steps[row + j] = step
    end
    best, best_above, run, run_above = best_above, best, run_above, run
  end
end

local function find_partners(old, new, squeezed)
  fill_steps(old, new, squeezed)
  local partner, stride = {}, #new + 1
  local i, j, inside = #old, #new, false
  while i > 0 and j > 0 do
    local step = steps[i * stride + j]
    local move = step % along
    if inside or move == pair then
      partner[i] = j
      inside = step >= along
      i, j = i - 1, j - 1
    elseif move == skip_old then
      i = i - 1
    else
      j = j - 1
    end
  end
  return partner
end

local function weigh_rows(tokens)
  local weights = {}
  for _, token in ipairs(tokens) do
    weights[token.row] = (weights[token.row] or 0) + token.weight
  end
  return weights
end

local function linked_rows(old, new, partner)
  local links, link = {}, nil
  for i, token in ipairs(old) do
    local other = new[partner[i]]
    if other then
      if not link or link.old ~= token.row or link.new ~= other.row then
        link = { old = token.row, new = other.row, weight = 0 }
        links[#links + 1] = link
      end
      link.weight = link.weight + token.weight
    end
  end
  return links
end

local function group_rows(old, new, partner)
  local old_weights, new_weights = weigh_rows(old), weigh_rows(new)
  local groups = {}
  for _, link in ipairs(linked_rows(old, new, partner)) do
    if link.weight >= min_shared_weight * math.min(old_weights[link.old], new_weights[link.new]) then
      local group = groups[#groups]
      if group and (link.old <= group.old.last or link.new <= group.new.last) then
        group.old.last, group.new.last = math.max(group.old.last, link.old), math.max(group.new.last, link.new)
      else
        groups[#groups + 1] = { old = { first = link.old, last = link.old }, new = { first = link.new, last = link.new } }
      end
    end
  end
  return groups
end

local function contains(rows, row)
  return row >= rows.first and row <= rows.last
end

local function find_closing_rows(groups, old, new, partner)
  local old_closing, new_closing = brackets.match_tokens(old), brackets.match_tokens(new)
  local found, at = {}, 1
  for index, token in ipairs(old) do
    while groups[at] and token.row > groups[at].old.last do
      at = at + 1
    end
    local group, other = groups[at], new[partner[index]]
    if not group then
      break
    end
    local old_close, new_close = old[old_closing[index]], new[new_closing[partner[index]]]
    if old_close and new_close and contains(group.old, token.row) and contains(group.new, other.row) then
      found[#found + 1] = { group = group, after = groups[at + 1], old = old_close.row, new = new_close.row }
    end
  end
  return found
end

local function extend_to_closing_rows(groups, old, new, partner, beyond)
  for _, closing in ipairs(find_closing_rows(groups, old, new, partner)) do
    local group, after = closing.group, closing.after or beyond
    if closing.old <= group.old.last and closing.new < after.new.first then
      group.new.last = math.max(group.new.last, closing.new)
    end
    if closing.new <= group.new.last and closing.old < after.old.first then
      group.old.last = math.max(group.old.last, closing.old)
    end
  end
end

function M.find(old, new, lines, beyond)
  local old_row, new_row = old[1].row, new[1].row
  if old_row == old[#old].row and new_row == new[#new].row then
    return { { old = { first = old_row, last = old_row }, new = { first = new_row, last = new_row } } }
  end
  local squeezed = { old = vim.tbl_map(squeeze, lines.old), new = vim.tbl_map(squeeze, lines.new) }
  local partner = find_partners(old, new, squeezed)
  local groups = group_rows(old, new, partner)
  extend_to_closing_rows(groups, old, new, partner, beyond)
  return groups
end

return M
