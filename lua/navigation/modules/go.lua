local paths = require("navigation.modules.paths")

local module_folders = {}

local function used_folders(folders, workspace)
  local text = folders:read(paths.join(workspace, "go.work")):gsub("//[^\n]*", "")
  local listed = (text:match("use%s*(%b())") or ""):sub(2, -2)
  for single in text:gmatch("use%s+([^%s(]+)") do
    listed = listed .. "\n" .. single
  end
  return vim.tbl_map(function(folder)
    return paths.normalize(paths.join(workspace, folder))
  end, vim.split(listed, "%s+", { trimempty = true }))
end

local function read_module_folders(folders, project_folder)
  local found = {}
  for _, folder in ipairs(vim.list_extend(used_folders(folders, project_folder), { project_folder })) do
    local module = folders:read(paths.join(folder, "go.mod")):match("module%s+(%S+)")
    if module then
      found[module] = folder
    end
  end
  return found
end

local function folders_of_modules(folders, path)
  local folder = folders:nearest_with(path, "go.work") or folders:nearest_with(path, "go.mod")
  if not folder then
    return {}
  end
  local place = folders.root .. "/" .. folder
  module_folders[place] = module_folders[place] or read_module_folders(folders, folder)
  return module_folders[place]
end

return function(folders, path, module)
  local longest = ""
  local known = folders_of_modules(folders, path)
  for name in pairs(known) do
    if #name > #longest and vim.startswith(module .. "/", name .. "/") then
      longest = name
    end
  end
  if longest == "" then
    return { is_outside = next(known) ~= nil }
  end
  local folder = paths.join(known[longest], module:sub(#longest + 2))
  if folders:is_folder(folder) then
    return { folder = folder, is_package = true }
  end
end
