local language_traits = require("navigation.language_traits")
local paths = require("navigation.modules.paths")

local M = {}

local ecma = require("navigation.modules.ecma")
local locators = {
  go = require("navigation.modules.go"),
  javascript = ecma,
  lua = require("navigation.modules.lua"),
  python = require("navigation.modules.python"),
  rust = require("navigation.modules.rust"),
  tsx = ecma,
  typescript = ecma,
}

M.SAME, M.INSIDE, M.SIMILAR = 1, 2, 3

function M.locate(folders, source, module)
  local locator = locators[source.language]
  local located = locator and locator(folders, source.path, module) or {}
  local traits = language_traits.of(source.language)
  local folder_like = traits.folder_like_module_pattern
  located.module = module
  located.segments = vim.split(module, "[./@~#]+", { trimempty = true })
  located.folder_is_package = traits.modules_are_folders or false
  located.may_be_similar = folder_like ~= nil and module:find(folder_like) ~= nil
  return located
end

local function ends_with(path, segments)
  return vim.endswith("/" .. path, "/" .. table.concat(segments, "/"))
end

local function stem_of(path)
  local stem = path:gsub("%.[^./]+$", "")
  return (stem:gsub("/__init__$", ""):gsub("/index$", ""):gsub("/init$", ""):gsub("/mod$", ""))
end

local function closeness_by_name(located, path)
  local segments, folder = located.segments, paths.parent(path)
  if #segments > 1 and ends_with(located.folder_is_package and folder or stem_of(path), segments) then
    return M.SAME
  elseif #segments > 1 and ("/" .. path):find("/" .. table.concat(segments, "/") .. "/", 1, true) then
    return M.INSIDE
  elseif located.may_be_similar and ("/" .. path):find("/" .. segments[#segments] .. "/", 1, true) then
    return M.SIMILAR
  end
end

function M.is_found(located)
  return located.file ~= nil or located.folder ~= nil
end

function M.main_file(root, located)
  if located.file or not located.folder then
    return located.file
  end
  local name = located.folder:match("[^/]+$") or ""
  local files = {}
  for file, kind in vim.fs.dir(root .. "/" .. located.folder) do
    if kind == "file" and file:find("%.go$") and not file:find("_test%.go$") then
      table.insert(files, file)
    end
  end
  table.sort(files)
  local main = vim.iter({ name .. ".go", "doc.go" }):find(function(file)
    return vim.list_contains(files, file)
  end) or files[1]
  return main and paths.join(located.folder, main)
end

function M.closeness(located, path)
  if not M.is_found(located) then
    return not located.is_outside and located.segments[1] and closeness_by_name(located, path) or nil
  elseif located.file == path or located.is_package and paths.parent(path) == located.folder then
    return M.SAME
  end
  local is_inside = not located.is_package and vim.startswith(path, located.folder .. "/")
  return is_inside and M.INSIDE or nil
end

return M
