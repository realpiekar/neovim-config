local hunks = require("config.format.hunks")
local list_markers = require("config.format.list_markers")
local M = {}

local function shared_length(left, right)
  local shorter = math.min(#left, #right)
  for index = 1, shorter do
    if left:byte(index) ~= right:byte(index) then
      return index - 1
    end
  end
  return shorter
end

local function text_edit(first_row, first_column, last_row, last_column, text)
  return {
    range = {
      start = { line = first_row, character = first_column },
      ["end"] = { line = last_row, character = last_column },
    },
    newText = text,
  }
end

local function replacement_edit(lines, first, last, text)
  local prefix = shared_length(lines[first], text)
  text = text:sub(prefix + 1)
  local replaced = first == last and lines[last]:sub(prefix + 1) or lines[last]
  local suffix = shared_length(replaced:reverse(), text:reverse())
  return text_edit(first - 1, prefix, last - 1, #lines[last] - suffix, text:sub(1, #text - suffix))
end

local function hunk_edit(lines, formatted, hunk)
  local start, count, new_start, new_count = unpack(hunk)
  local text = table.concat(formatted, "\n", new_start, new_start + new_count - 1)
  if count == 0 then
    return text_edit(start, 0, start, 0, text .. (start < #lines and "\n" or ""))
  elseif new_count == 0 then
    return text_edit(start - 1, 0, start + count - 1, 0, "")
  end
  return replacement_edit(lines, start, start + count - 1, text)
end

local function last_touched_line(hunk)
  local start, count, _, new_count = unpack(hunk)
  if count > 0 and new_count > 0 then
    return start + count - 1
  end
  return start + math.max(count, 1)
end

local function hunks_in(lines, formatted, range)
  local first, last = unpack(range)
  local found = {}
  for _, hunk in ipairs(hunks.between(lines, formatted)) do
    local touched = last_touched_line(hunk)
    if hunk[1] <= last and first <= touched then
      found[#found + 1] = hunk
      local line_below = touched + 1
      last = math.max(last, line_below)
    end
  end
  return found, last
end

local function with_markers_of_neighbours(lines, formatted, range)
  local found = hunks_in(lines, formatted, range)
  return list_markers.keep_in_unfinished_lists(lines, formatted, function(lnum)
    return vim.iter(found):any(function(hunk)
      return hunk[1] <= lnum and lnum < hunk[1] + hunk[2]
    end)
  end)
end

function M.between(lines, formatted, range)
  if range then
    formatted = with_markers_of_neighbours(lines, formatted, range)
  end
  local found, last = hunks_in(lines, formatted, range or { 1, #lines })
  local edits = vim.tbl_map(function(hunk)
    return hunk_edit(lines, formatted, hunk)
  end, found)
  local reaches_end = last >= #lines
  return edits, reaches_end
end

function M.mark_modified(lines)
  local row, column = #lines - 1, #lines[#lines]
  return text_edit(row, column, row, column, "")
end

return M
