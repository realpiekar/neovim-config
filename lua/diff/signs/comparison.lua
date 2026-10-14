local first_line = require("diff.hunks").first_line
local M = {}
local max_refined_lines, max_refined_changes = 20000, 600
local old_side, new_side = 1, 3
M.old_side, M.new_side = old_side, new_side

local function follows(previous, hunk)
  return previous and first_line(previous, new_side) + previous[4] == first_line(hunk, new_side)
end

local function join(hunks, fits)
  local joined = {}
  for _, hunk in ipairs(hunks) do
    local last = joined[#joined]
    if follows(last, hunk) and fits(last, hunk) then
      for _, side in ipairs({ old_side, new_side }) do
        local first = first_line(last, side)
        last[side + 1] = last[side + 1] + hunk[side + 1]
        last[side] = last[side + 1] == 0 and first - 1 or first
      end
    else
      joined[#joined + 1] = { hunk[1], hunk[2], hunk[3], hunk[4] }
    end
  end
  return joined
end

local function find_hunks(old, new)
  local ignore_spacing = vim.g.diff_ignore_whitespace or false
  local function joined(lines)
    return #lines > 0 and table.concat(lines, "\n") .. "\n" or ""
  end
  local hunks = vim.text.diff(joined(old.lines), joined(new.lines), {
    result_type = "indices", algorithm = "patience", indent_heuristic = true, ignore_whitespace = ignore_spacing,
  })
  local changed = 0
  for _, hunk in ipairs(hunks) do
    changed = changed + hunk[2] + hunk[4]
  end
  if changed > 0 and changed <= max_refined_changes and #old.lines + #new.lines <= max_refined_lines then
    hunks = require("diff.algorithm").hunks(old.lines, new.lines, nil, ignore_spacing, { cells = 200000 })
  end
  local last = hunks[#hunks]
  if old.eol ~= new.eol and not ignore_spacing and #old.lines > 0 and #new.lines > 0
    and not (last and first_line(last, old_side) + last[2] > #old.lines) then
    hunks[#hunks + 1] = { #old.lines, 1, #new.lines, 1 }
  end
  return hunks
end

local function kinds_of_lines(parts)
  local kinds = {}
  for _, part in ipairs(parts) do
    for offset = 0, part[4] - 1 do
      kinds[part[3] + offset] = offset < part[2] and "change" or "add"
    end
    if part[4] > 0 and part[2] > part[4] then
      kinds[part[3] + part[4] - 1] = "changedelete"
    end
  end
  for index, part in ipairs(parts) do
    if part[4] == 0 then
      if follows(parts[index - 1], part) then
        kinds[part[3]] = "changedelete"
      elseif parts[index + 1] and follows(part, parts[index + 1]) then
        kinds[part[3] + 1] = "changedelete"
      elseif part[3] == 0 then
        kinds[1] = "topdelete"
      else
        kinds[part[3]] = kinds[part[3]] or "delete"
      end
    end
  end
  return kinds
end

function M.compare(old, new)
  local parts = join(find_hunks(old, new), function(one, two)
    return one[2] == 0 and two[4] == 0 or one[4] == 0 and two[2] == 0
  end)
  return { kinds = kinds_of_lines(parts), parts = parts, groups = join(parts, function() return true end) }
end

function M.translator(groups, from, to)
  local index, shift = 1, 0
  return function(lnum)
    local group = groups[index]
    while group and lnum >= first_line(group, from) + group[from + 1] do
      shift, index = shift + group[to + 1] - group[from + 1], index + 1
      group = groups[index]
    end
    return (not group or lnum < first_line(group, from)) and lnum + shift or nil
  end
end

function M.group_at(comparison, lnum)
  for _, group in ipairs(comparison.groups) do
    local first = math.max(group[3], 1)
    if lnum >= first and lnum < first + math.max(group[4], 1) then
      return group
    end
  end
end

function M.change_at(state, lnum)
  local group = M.group_at(state.unstaged, lnum)
  if group then
    return { group = group, old = state.index, new = state.buffer }
  end
  local line = M.translator(state.unstaged.groups, new_side, old_side)(lnum)
  group = line and M.group_at(state.staged, line)
  return group and { group = group, old = state.head, new = state.index, staged = true }
end

function M.lines_of(text, group, side)
  local first = first_line(group, side)
  return vim.list_slice(text.lines, first, first + group[side + 1] - 1)
end

function M.replace(target, source, group, from, to)
  local first = first_line(group, from)
  local after = first + group[from + 1]
  local lines = vim.list_slice(target.lines, 1, first - 1)
  vim.list_extend(lines, M.lines_of(source, group, to))
  vim.list_extend(lines, target.lines, after)
  return vim.tbl_extend("force", target, { lines = lines, eol = (after > #target.lines and source or target).eol })
end

return M
