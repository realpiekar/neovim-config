local paths = require("navigation.modules.paths")

local extensions = { "ts", "tsx", "d.ts", "js", "jsx", "mjs", "cjs", "mts", "cts" }
local package_folders = { "packages", "libs", "apps", "modules", "" }

local file_endings, index_endings = { "" }, {}
for _, folder in ipairs({ "/index", "/src/index" }) do
  for _, extension in ipairs(extensions) do
    table.insert(index_endings, folder .. "." .. extension)
  end
end
for _, extension in ipairs(extensions) do
  table.insert(file_endings, "." .. extension)
end

local function located_at(folders, stem)
  local file = folders:first_file(stem, file_endings) or folders:first_file(stem:gsub("%.[mc]?jsx?$", ""), file_endings)
  local is_folder = folders:is_folder(stem)
  if file or is_folder then
    return { file = file or folders:first_file(stem, index_endings), folder = stem }
  end
end

local function places_in_repository(module)
  local alias, inside = module:match("^([@~#][^/]*)/(.+)$")
  if not alias then
    return { module }
  end
  local package, rest = inside:match("^([^/]+)/(.+)$")
  local places = { inside, "src/" .. inside }
  return package and #alias > 1 and vim.list_extend(places, { package .. "/src/" .. rest }) or places
end

return function(folders, path, module)
  if module:find("^%.") then
    return located_at(folders, paths.normalize(paths.join(paths.parent(path), module)))
  end
  for _, folder in ipairs(paths.up_to_root(path)) do
    for _, place in ipairs(places_in_repository(module)) do
      for _, package_folder in ipairs(package_folders) do
        local located = located_at(folders, paths.join(folder, package_folder, place))
        if located then
          return located
        end
      end
    end
  end
end
