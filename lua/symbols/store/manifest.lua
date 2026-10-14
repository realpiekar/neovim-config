local disk = require("symbols.store.disk")
local kinds = require("symbols.kinds")
local M = {}

local uv = vim.uv
local file_name = "manifest.json"
local opened = {}

function M.directory(root)
  local name = vim.fs.basename(root):gsub("[^%w._-]", "_")
  return ("%s/symbols/%s-%s"):format(vim.fn.stdpath("cache"), name, vim.fn.sha256(root):sub(1, 12))
end

function M.segment_path(directory, id)
  return ("%s/%s.rows"):format(directory, id)
end

local function is_range(range, limit)
  return type(range) == "table" and type(range[1]) == "number" and type(range[2]) == "number"
    and 0 <= range[1] and range[1] <= range[2] and range[2] <= limit
end

local function are_ranges(ranges, limit)
  return type(ranges) == "table" and vim.iter(ranges):all(function(range)
    return is_range(range, limit)
  end)
end

local function is_segment(directory, segment)
  if type(segment) ~= "table" or type(segment.id) ~= "string" or not segment.id:find("^[%w-]+$") then
    return false
  end
  local stat = uv.fs_stat(M.segment_path(directory, segment.id))
  return stat ~= nil and stat.size == segment.size and type(segment.symbols) == "number"
    and are_ranges(segment.sections, segment.size) and #segment.sections == kinds.section_count
    and are_ranges(segment.dead, segment.size)
end

local function is_sound(directory, manifest)
  return type(manifest) == "table" and type(manifest.root) == "string" and type(manifest.fingerprint) == "string"
    and type(manifest.files) == "string" and manifest.files:find("^files%-%x+$") ~= nil
    and type(manifest.segments) == "table" and vim.iter(manifest.segments):all(function(segment)
      return is_segment(directory, segment)
    end)
end

local function load(directory)
  local ok, manifest = pcall(vim.json.decode, disk.read(directory .. "/" .. file_name) or "")
  return ok and is_sound(directory, manifest) and manifest or nil
end

local function stamp(directory)
  local stat = uv.fs_stat(directory .. "/" .. file_name)
  return stat and ("%d.%d.%d.%d"):format(stat.ino, stat.size, stat.mtime.sec, stat.mtime.nsec)
end

function M.read(directory)
  local now = stamp(directory)
  local known = opened[directory]
  if not known or known.stamp ~= now then
    known = { stamp = now, manifest = now and load(directory) }
    opened[directory] = known
  end
  return known.manifest
end

function M.forget(directory)
  opened[directory] = nil
end

function M.write(directory, manifest)
  disk.write(directory .. "/" .. file_name, vim.json.encode(manifest))
end

function M.read_files(directory, manifest)
  local files = {}
  for line in (disk.read(directory .. "/" .. manifest.files) or ""):gmatch("[^\n]+") do
    local file_stamp, segment, path = line:match("^(%S+) (%S+) (.+)$")
    if path then
      files[path] = { stamp = file_stamp, segment = segment }
    end
  end
  return files
end

function M.write_files(directory, manifest, files)
  local lines = {}
  for path, file in pairs(files) do
    table.insert(lines, ("%s %s %s\n"):format(file.stamp, file.segment, path))
  end
  manifest.files, manifest.file_count = ("files-%x"):format(uv.hrtime()), #lines
  disk.write(directory .. "/" .. manifest.files, table.concat(lines))
end

function M.live_ranges(segment, section)
  local from, to = unpack(segment.sections[section])
  local ranges = {}
  for _, dead in ipairs(segment.dead) do
    if dead[2] > from and dead[1] < to then
      if dead[1] > from then
        table.insert(ranges, { from, dead[1] })
      end
      from = dead[2]
    end
  end
  if from < to then
    table.insert(ranges, { from, to })
  end
  return ranges
end

return M
