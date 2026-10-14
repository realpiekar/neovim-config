local cleanup = require("symbols.build.cleanup")
local files = require("symbols.build.files")
local fingerprint = require("symbols.build.fingerprint")
local manifests = require("symbols.store.manifest")
local pool = require("symbols.build.pool")
local segments = require("symbols.build.segments")
local M = {}

local always_merged_bytes, most_segments, most_wasted = 4 * 1000 * 1000, 8, 0.2
local shortest_save_gap_ms, save_gap_growth, most_workers = 300, 0.1, 8

local function load(directory, root, wanted_fingerprint)
  local manifest = manifests.read(directory)
  if manifest and manifest.root == root and manifest.fingerprint == wanted_fingerprint then
    return manifest, manifests.read_files(directory, manifest)
  end
  return { root = root, fingerprint = wanted_fingerprint, complete = false, segments = {} }, {}
end

local function compare(known, current)
  local stale, gone = {}, {}
  for path, stamp in pairs(current) do
    if not known[path] or known[path].stamp ~= stamp then
      stale[path] = stamp
    end
  end
  for path in pairs(known) do
    if not current[path] then
      gone[path] = true
    end
  end
  return stale, gone
end

local function drop_rows(state, paths)
  local by_segment = {}
  for path in pairs(paths) do
    local known = state.known[path]
    if known then
      by_segment[known.segment] = by_segment[known.segment] or {}
      by_segment[known.segment][path] = true
      state.known[path] = nil
    end
  end
  for _, segment in ipairs(state.manifest.segments) do
    if by_segment[segment.id] then
      segments.kill_rows(state.directory, segment, by_segment[segment.id])
    end
  end
end

local function add_segment(state, segment, stamps)
  drop_rows(state, stamps)
  table.insert(state.manifest.segments, segment)
  for path, stamp in pairs(stamps) do
    state.known[path] = { stamp = stamp, segment = segment.id }
  end
end

local function merge_from(state, first)
  local all = state.manifest.segments
  local merged = segments.merge(state.directory, vim.list_slice(all, first))
  local replaced = {}
  for position = #all, first, -1 do
    replaced[table.remove(all).id] = true
  end
  table.insert(all, merged)
  for _, known in pairs(state.known) do
    known.segment = replaced[known.segment] and merged.id or known.segment
  end
end

local function merge_when_scattered(state)
  local all = state.manifest.segments
  local total_bytes, scattered_bytes = 0, 0
  for position, segment in ipairs(all) do
    total_bytes = total_bytes + segment.size
    scattered_bytes = scattered_bytes + segments.dead_bytes(segment) + (position > 1 and segment.size or 0)
  end
  local is_cheap = total_bytes < always_merged_bytes
  if scattered_bytes > 0 and (is_cheap or scattered_bytes > total_bytes * most_wasted) then
    merge_from(state, 1)
  elseif #all > most_segments then
    merge_from(state, 2)
  end
end

local function save(state)
  local manifest = state.manifest
  manifest.symbol_count = 0
  for _, segment in ipairs(manifest.segments) do
    manifest.symbol_count = manifest.symbol_count + segment.symbols
  end
  manifests.write_files(state.directory, manifest, state.known)
  manifests.write(state.directory, manifest)
end

local function parse(state, stale, report)
  local workers = math.max(1, math.min(most_workers, math.floor(vim.uv.available_parallelism() / 2)))
  local total, parsed = vim.tbl_count(stale), 0
  local started_ms, next_save_ms = vim.uv.now(), 0
  report({ parsed = 0, total = total })
  pool.run(state.manifest.root, state.directory, stale, workers, function(segment, paths)
    local stamps = {}
    for _, path in ipairs(paths) do
      stamps[path] = stale[path]
    end
    add_segment(state, segment, stamps)
    parsed = parsed + #paths
    if not state.manifest.complete and vim.uv.now() > next_save_ms then
      save(state)
      local worked_ms = vim.uv.now() - started_ms
      next_save_ms = vim.uv.now() + math.max(shortest_save_gap_ms, worked_ms * save_gap_growth)
      report({ parsed = parsed, total = total })
    end
  end)
end

function M.update(root, directory, report)
  local wanted_fingerprint, available = fingerprint.compute()
  local manifest, known = load(directory, root, wanted_fingerprint)
  local state = { directory = directory, manifest = manifest, known = known }
  local stale, gone = compare(known, files.list(root, available))
  if manifest.complete and not next(stale) and not next(gone) then
    return
  end
  drop_rows(state, gone)
  if next(stale) then
    parse(state, stale, report)
  end
  merge_when_scattered(state)
  manifest.complete = true
  save(state)
  cleanup.remove_leftovers(directory, manifest)
  cleanup.remove_lost_projects(directory)
end

return M
