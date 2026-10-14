local line_groups = require("diff.algorithm.line_groups")
local reflow = require("diff.algorithm.reflow")
local similar_lines = require("diff.algorithm.similar_lines")
local tokens = require("diff.algorithm.tokens")
local word_changes = require("diff.algorithm.word_changes")
local M = {}

M.max_cells = 1500000

local max_bytes = 400000
local min_cells_per_line_pair = 9
local bytes_per_cell = 10 * 10
local min_share = 0.25
local sides = { "old", "new" }

local function count_bytes(lines)
  local count = 0
  for _, line in ipairs(lines) do
    count = count + #line
  end
  return count
end

local function too_large(old_lines, new_lines, budget)
  if budget.cells < min_cells_per_line_pair * #old_lines * #new_lines then
    return true
  end
  local old_bytes, new_bytes = count_bytes(old_lines), count_bytes(new_lines)
  return old_bytes + new_bytes > max_bytes or old_bytes * new_bytes > bytes_per_cell * M.max_cells
end

local function spend(budget, cells)
  if cells > M.max_cells or cells > budget.cells then
    return false
  end
  budget.cells = budget.cells - cells
  return true
end

local function add_mark_rows(rows, lines, limit)
  while rows.last < limit and lines[rows.last + 1]:find("^%s*%p+%s*$") do
    rows.last = rows.last + 1
  end
end

local function drop_last_row(rows, list, spans)
  while #list > 0 and list[#list].row == rows.last do
    list[#list] = nil
  end
  while #spans > 0 and spans[#spans].row == rows.last do
    spans[#spans] = nil
  end
  rows.last = rows.last - 1
end

local function compare_group(group, all_tokens, lines, after)
  local certain = { old = group.old.last, new = group.new.last }
  group.tokens = {}
  for _, side in ipairs(sides) do
    add_mark_rows(group[side], lines[side], after[side].first - 1)
    group.tokens[side] = tokens.in_rows(all_tokens[side], group[side])
  end
  tokens.weigh(group.tokens.old, group.tokens.new)
  group.words, group.share = word_changes.compare(group.tokens.old, group.tokens.new)
  for _, side in ipairs(sides) do
    while group[side].last > certain[side] and not group.words.kept[side][group[side].last] do
      drop_last_row(group[side], group.tokens[side], group.words[side])
    end
  end
end

local function find_groups(all_tokens, lines, beyond)
  tokens.weigh(all_tokens.old, all_tokens.new)
  local groups = {}
  local found = line_groups.find(all_tokens.old, all_tokens.new, lines, beyond)
  for index, group in ipairs(found) do
    compare_group(group, all_tokens, lines, found[index + 1] or beyond)
    if group.share >= min_share then
      groups[#groups + 1] = group
    end
  end
  return groups
end

local function shift_rows(group, side, offset)
  local rows, words = group[side], group.words
  rows.first, rows.last = rows.first + offset, rows.last + offset
  for _, token in ipairs(group.tokens[side]) do
    token.row = token.row + offset
  end
  for _, span in ipairs(words[side]) do
    span.row = span.row + offset
  end
  local kept = {}
  for row in pairs(words.kept[side]) do
    kept[row + offset] = true
  end
  words.kept[side] = kept
end

local function slice_skipped(skipped, first, last)
  local slice
  for row = first, last do
    if skipped and skipped[row] then
      slice = slice or {}
      slice[row - first + 1] = true
    end
  end
  return slice
end

function M.slice(text, first, last)
  return { lines = vim.list_slice(text.lines, first, last), skipped = slice_skipped(text.skipped, first, last) }
end

local function align_between(old, new, after, before, budget)
  local old_first, new_first = after.old.last + 1, after.new.last + 1
  if before.old.first <= old_first or before.new.first <= new_first then
    return {}
  end
  local old_slice = M.slice(old, old_first, before.old.first - 1)
  local new_slice = M.slice(new, new_first, before.new.first - 1)
  local groups = M.align(old_slice, new_slice, budget)
  for _, group in ipairs(groups) do
    shift_rows(group, "old", old_first - 1)
    shift_rows(group, "new", new_first - 1)
  end
  return groups
end

local function follows_directly(previous, group)
  return previous.old.last + 1 == group.old.first or previous.new.last + 1 == group.new.first
end

local function add_groups_between(groups, old, new, beyond, budget)
  local complete = {}
  local reached = { old = { last = 0 }, new = { last = 0 } }
  for _, group in ipairs(groups) do
    vim.list_extend(complete, align_between(old, new, reached, group, budget))
    local previous = complete[#complete]
    if previous and follows_directly(previous, group) then
      reflow.join(previous, group)
    end
    complete[#complete + 1] = group
    reached = group
  end
  return vim.list_extend(complete, align_between(old, new, reached, beyond, budget))
end

function M.align(old, new, budget)
  if too_large(old.lines, new.lines, budget) then
    return {}, true
  end
  local all_tokens = { old = tokens.read(old.lines, old.skipped), new = tokens.read(new.lines, new.skipped) }
  if #all_tokens.old == 0 or #all_tokens.new == 0 then
    return {}
  end
  if not spend(budget, #all_tokens.old * #all_tokens.new) then
    return {}, true
  end
  local beyond = { old = { first = #old.lines + 1 }, new = { first = #new.lines + 1 } }
  local groups = find_groups(all_tokens, { old = old.lines, new = new.lines }, beyond)
  if #groups == 0 then
    return similar_lines.find(all_tokens.old, all_tokens.new, min_share)
  end
  return add_groups_between(groups, old, new, beyond, budget)
end

return M
