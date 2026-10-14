local manifests = require("symbols.store.manifest")
local M = {}

local oldest_leftover_s = 60
local data_names = { "%.rows$", "^files%-", "%.tmp$", "^lock%." }

local function is_data(name)
  return vim.iter(data_names):any(function(pattern)
    return name:find(pattern) ~= nil
  end)
end

local function is_old(path)
  local stat = vim.uv.fs_stat(path)
  return stat ~= nil and os.time() - stat.mtime.sec > oldest_leftover_s
end

function M.remove_leftovers(directory, manifest)
  local used = { [manifest.files] = true }
  for _, segment in ipairs(manifest.segments) do
    used[vim.fs.basename(manifests.segment_path(directory, segment.id))] = true
  end
  for name in vim.fs.dir(directory) do
    local path = directory .. "/" .. name
    if is_data(name) and not used[name] and is_old(path) then
      vim.uv.fs_unlink(path)
    end
  end
end

function M.remove_lost_projects(directory)
  local parent = vim.fs.dirname(directory)
  for name, kind in vim.fs.dir(parent) do
    local other = parent .. "/" .. name
    local manifest = kind == "directory" and other ~= directory and manifests.read(other)
    if manifest and not vim.uv.fs_stat(manifest.root) then
      vim.fs.rm(other, { recursive = true, force = true })
    end
  end
end

return M
