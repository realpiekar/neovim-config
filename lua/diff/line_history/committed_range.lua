local region = require("diff.hunks").region
local M = {}

local to_end_of_file = math.huge

local function split_into_stretches(parts)
  local stretches, old_next, new_next = {}, 1, 1
  local function add_changed(old_count, new_count)
    stretches[#stretches + 1] = {
      old_first = old_next, old_count = old_count, new_first = new_next, new_count = new_count,
    }
    old_next, new_next = old_next + old_count, new_next + new_count
  end
  local function add_unchanged(count)
    add_changed(count, count)
  end
  for _, part in ipairs(parts) do
    local _, old_count, new_first, new_count = unpack(region(part))
    add_unchanged(new_first - new_next)
    add_changed(old_count, new_count)
  end
  add_unchanged(to_end_of_file)
  return stretches
end

local function committed_lines(stretch, first, last)
  local first_offset = math.max(first - stretch.new_first, 0)
  local last_offset = math.min(last - stretch.new_first, stretch.new_count - 1)
  if first_offset > last_offset or first_offset >= stretch.old_count then
    return nil
  end
  local selected_to_end = last_offset == stretch.new_count - 1
  local last_old_offset = stretch.old_count - 1
  if not selected_to_end then
    last_old_offset = math.min(last_offset, last_old_offset)
  end
  return stretch.old_first + first_offset, stretch.old_first + last_old_offset
end

function M.find(parts, first, last)
  local committed_first, committed_last
  for _, stretch in ipairs(split_into_stretches(parts)) do
    local stretch_first, stretch_last = committed_lines(stretch, first, last)
    committed_first = committed_first or stretch_first
    committed_last = stretch_last or committed_last
  end
  return committed_first, committed_last
end

return M
