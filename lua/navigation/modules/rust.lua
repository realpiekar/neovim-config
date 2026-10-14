local paths = require("navigation.modules.paths")

local crates = {}

local function folder_of_module(path)
  local folder, name = path:match("^(.*)/([^/]+)%.rs$")
  if not folder or name == "mod" or name == "lib" or name == "main" then
    return folder or ""
  end
  return folder .. "/" .. name
end

local function member_folders(folders, manifest)
  local found = {}
  for pattern in (manifest:match("members%s*=%s*(%b[])") or ""):gmatch('"([^"]+)"') do
    local parent = pattern:match("^(.*)/%*$")
    if parent then
      for name in vim.fs.dir(folders.root .. "/" .. parent) do
        table.insert(found, parent .. "/" .. name)
      end
    else
      table.insert(found, pattern)
    end
  end
  return found
end

local function read_crates(folders)
  local found = {}
  for _, folder in ipairs(vim.list_extend(member_folders(folders, folders:read("Cargo.toml")), { "" })) do
    local name = folders:read(paths.join(folder, "Cargo.toml")):match('name%s*=%s*"([^"]+)"')
    if name then
      found[name:gsub("-", "_")] = paths.join(folder, "src")
    end
  end
  return found
end

local function folder_of_crate(folders, path)
  local crate = folders:nearest_with(path, "Cargo.toml")
  local place = crate and paths.join(crate, "src")
  if place and not folders:is_folder(place) then
    return folders:nearest_with(path, "main.rs") or folders:nearest_with(path, "lib.rs")
  end
  return place
end

local function starting_folder(folders, path, first)
  if first == "crate" then
    return folder_of_crate(folders, path)
  elseif first == "self" then
    return folder_of_module(path)
  elseif first == "super" then
    return paths.parent(folder_of_module(path))
  end
  crates[folders.root] = crates[folders.root] or read_crates(folders)
  return crates[folders.root][first]
end

return function(folders, path, module)
  local segments = vim.split(module, ".", { plain = true, trimempty = true })
  local folder = starting_folder(folders, path, table.remove(segments, 1) or "self")
  while folder and segments[1] == "super" do
    folder = paths.parent(folder)
    table.remove(segments, 1)
  end
  local own_files = { ".rs", "/mod.rs", "/lib.rs", "/main.rs" }
  local located = folder and { file = folders:first_file(folder, own_files), folder = folder }
  for _, segment in ipairs(segments) do
    folder = paths.join(folder or folder_of_module(path), segment)
    local file = folders:first_file(folder, { ".rs", "/mod.rs" })
    if not file then
      break
    end
    located = { file = file, folder = folder }
  end
  return located
end
