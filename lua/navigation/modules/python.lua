local paths = require("navigation.modules.paths")

local source_folders = { "", "src", "lib", "python" }
local endings = { ".py", "/__init__.py", ".pyi", "/__init__.pyi" }

local function search_folders(folders, path, dots)
  if dots > 0 then
    return { paths.up_to_root(path)[dots] }
  end
  local found = {}
  for _, folder in ipairs(paths.up_to_root(path)) do
    if not folders:is_file(paths.join(folder, "__init__.py")) then
      for _, inner in ipairs(source_folders) do
        table.insert(found, paths.join(folder, inner))
      end
    end
  end
  return found
end

return function(folders, path, module)
  local dots, name = module:match("^(%.*)%s*(.*)$")
  local inner = name:gsub("%.", "/")
  for _, folder in ipairs(search_folders(folders, path, #dots)) do
    local stem = paths.join(folder, inner)
    local file = folders:first_file(stem, inner == "" and { "/__init__.py" } or endings)
    if file or folders:is_folder(stem) then
      return { file = file, folder = stem }
    end
  end
end
