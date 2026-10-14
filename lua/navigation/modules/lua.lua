local paths = require("navigation.modules.paths")

return function(folders, path, module)
  local inner = module:gsub("%.", "/")
  for _, folder in ipairs(paths.up_to_root(path)) do
    for _, source_folder in ipairs({ "lua", "", "src" }) do
      local stem = paths.join(folder, source_folder, inner)
      local file = folders:first_file(stem, { ".lua", "/init.lua" })
      if file then
        return { file = file, folder = stem }
      end
    end
  end
end
