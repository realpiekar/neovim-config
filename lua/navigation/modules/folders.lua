local disk = require("symbols.store.disk")
local paths = require("navigation.modules.paths")

local M = {}

local Folders = {}
Folders.__index = Folders

function M.new(root)
  return setmetatable({ root = root, kinds = {} }, Folders)
end

function Folders:kind_of(path)
  if self.kinds[path] == nil then
    local is_reachable = path == "" or self:kind_of(paths.parent(path)) == "directory"
    local stat = is_reachable and vim.uv.fs_stat(self.root .. "/" .. path)
    self.kinds[path] = stat and stat.type or false
  end
  return self.kinds[path]
end

function Folders:is_file(path)
  return self:kind_of(path) == "file"
end

function Folders:is_folder(path)
  return self:kind_of(path) == "directory"
end

function Folders:read(path)
  return self:is_file(path) and disk.read(self.root .. "/" .. path) or ""
end

function Folders:first_file(stem, endings)
  for _, ending in ipairs(endings) do
    if self:is_file(stem .. ending) then
      return stem .. ending
    end
  end
end

function Folders:nearest_with(path, name)
  for _, folder in ipairs(paths.up_to_root(path)) do
    if self:is_file(paths.join(folder, name)) then
      return folder
    end
  end
end

return M
