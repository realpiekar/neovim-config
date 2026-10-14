local disk = require("symbols.store.disk")
local kinds = require("symbols.kinds")
local manifests = require("symbols.store.manifest")
local rows = require("symbols.rows")
local M = {}

local created = 0

local function new_id()
  created = created + 1
  return ("%x-%x-%x"):format(vim.uv.hrtime(), vim.uv.os_getpid(), created)
end

function M.empty()
  local sections = {}
  for section = 1, kinds.section_count do
    sections[section] = {}
  end
  return sections
end

function M.add(sections, section, line)
  table.insert(sections[section], rows.name(line) .. "\0" .. line)
end

function M.write(directory, sections)
  local id, pieces, size, symbols, places = new_id(), {}, 0, 0, {}
  for section, keyed in ipairs(sections) do
    table.sort(keyed)
    local from = size
    for index, text in ipairs(keyed) do
      keyed[index] = text:sub(text:find("\0", 1, true) + 1)
      size = size + #keyed[index] + 1
    end
    if keyed[1] then
      table.insert(pieces, table.concat(keyed, "\n") .. "\n")
    end
    places[section] = { from, size }
    symbols = symbols + #keyed
  end
  disk.write(manifests.segment_path(directory, id), table.concat(pieces))
  return { id = id, size = size, symbols = symbols, sections = places, dead = {} }
end

local function add_live_rows(directory, segment, sections)
  local content = assert(disk.read(manifests.segment_path(directory, segment.id)))
  for section = 1, kinds.section_count do
    for _, range in ipairs(manifests.live_ranges(segment, section)) do
      for line in content:sub(range[1] + 1, range[2]):gmatch("[^\n]+") do
        M.add(sections, section, line)
      end
    end
  end
end

function M.merge(directory, segments)
  local sections = M.empty()
  for _, segment in ipairs(segments) do
    add_live_rows(directory, segment, sections)
  end
  return M.write(directory, sections)
end

local function join_ranges(ranges)
  table.sort(ranges, function(a, b)
    return a[1] < b[1]
  end)
  local joined = {}
  for _, range in ipairs(ranges) do
    local last = joined[#joined]
    if last and last[2] == range[1] then
      last[2] = range[2]
    else
      table.insert(joined, range)
    end
  end
  return joined
end

function M.kill_rows(directory, segment, paths)
  local content = assert(disk.read(manifests.segment_path(directory, segment.id)))
  local dead = vim.list_extend({}, segment.dead)
  for section = 1, kinds.section_count do
    for _, range in ipairs(manifests.live_ranges(segment, section)) do
      for from, line, to in content:sub(range[1] + 1, range[2]):gmatch("()([^\n]+)\n()") do
        if paths[rows.path(line)] then
          table.insert(dead, { range[1] + from - 1, range[1] + to - 1 })
          segment.symbols = segment.symbols - 1
        end
      end
    end
  end
  segment.dead = join_ranges(dead)
end

function M.dead_bytes(segment)
  return vim.iter(segment.dead):fold(0, function(total, range)
    return total + range[2] - range[1]
  end)
end

return M
