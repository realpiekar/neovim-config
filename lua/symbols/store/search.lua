local kinds = require("symbols.kinds")
local manifests = require("symbols.store.manifest")
local rows = require("symbols.rows")
local M = {}

local uv = vim.uv
local longest_row, most_attempts = 4096, 3

local function is_live(segment, position)
  return not vim.iter(segment.dead):any(function(dead)
    return dead[1] <= position and position < dead[2]
  end)
end

local function row_from(file, position)
  local block = uv.fs_read(file, longest_row, position) or ""
  local stop = block:find("\n", 1, true)
  return stop and block:sub(1, stop - 1)
end

local function next_row_start(file, position)
  if position == 0 then
    return 0
  end
  local rest = row_from(file, position - 1)
  return rest and position + #rest
end

local function first_with_name(file, name, from, to)
  while from < to do
    local middle = math.floor((from + to) / 2)
    local start = next_row_start(file, middle)
    local row = start and start < to and row_from(file, start)
    if row and rows.name(row) < name then
      from = start + #row + 1
    else
      to = middle
    end
  end
  return from
end

local function rows_named(file, segment, name)
  local found = {}
  for section = 1, kinds.section_count do
    local from, to = unpack(segment.sections[section])
    local position = first_with_name(file, name, from, to)
    local row = position < to and row_from(file, position)
    while row and rows.name(row) == name do
      if is_live(segment, position) then
        table.insert(found, { section = section, text = row })
      end
      position = position + #row + 1
      row = position < to and row_from(file, position)
    end
  end
  return found
end

local function rows_in_sections(file, segment, sections)
  local found = {}
  for _, section in ipairs(sections) do
    for _, range in ipairs(manifests.live_ranges(segment, section)) do
      table.insert(found, { section = section, text = uv.fs_read(file, range[2] - range[1], range[1]) or "" })
    end
  end
  return found
end

local function read_segments(directory, segments, read)
  local results = {}
  for _, segment in ipairs(segments) do
    local file = uv.fs_open(manifests.segment_path(directory, segment.id), "r", 0)
    if not file then
      return nil
    end
    vim.list_extend(results, read(file, segment))
    uv.fs_close(file)
  end
  return results
end

local function read_index(directory, read)
  for _ = 1, most_attempts do
    local manifest = manifests.read(directory)
    local results = manifest and read_segments(directory, manifest.segments, read)
    if results then
      return results, manifest
    end
    manifests.forget(directory)
  end
  return {}
end

function M.find(directory, name)
  local found = read_index(directory, function(file, segment)
    return rows_named(file, segment, name)
  end)
  table.sort(found, function(a, b)
    if a.section ~= b.section then
      return a.section < b.section
    end
    return a.text < b.text
  end)
  return vim.tbl_map(function(row)
    return row.text
  end, found)
end

function M.texts(directory, sections, skipped_segments)
  local found, manifest = read_index(directory, function(file, segment)
    return skipped_segments[segment.id] and {} or rows_in_sections(file, segment, sections)
  end)
  local texts = {}
  for _, section in ipairs(sections) do
    for _, part in ipairs(found) do
      if part.section == section then
        table.insert(texts, part.text)
      end
    end
  end
  return texts, manifest
end

return M
