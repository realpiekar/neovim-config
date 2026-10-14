local tests = {}
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2))))

local function module_name(file)
  return (file:gsub("%.lua$", ""):gsub("/init$", ""):gsub("/", "."))
end

local function read_modules()
  local modules = {}
  for file, kind in vim.fs.dir(root .. "/lua", { depth = math.huge }) do
    if kind == "file" and file:find("%.lua$") then
      modules[module_name(file)] = table.concat(vim.fn.readfile(root .. "/lua/" .. file), "\n")
    end
  end
  return modules
end

local function read_dependencies(modules)
  local dependencies = {}
  for name, source in pairs(modules) do
    local found = {}
    for required in source:gmatch("require%s*%(?%s*[\"']([%w_.]+)[\"']") do
      if modules[required] and required ~= name then
        found[required] = true
      end
    end
    dependencies[name] = vim.tbl_keys(found)
    table.sort(dependencies[name])
  end
  return dependencies
end

local function find_cycle(dependencies)
  local finished, path, place = {}, {}, {}
  local function visit(name)
    if finished[name] then
      return
    elseif place[name] then
      return table.concat(vim.list_slice(path, place[name]), " -> ") .. " -> " .. name
    end
    path[#path + 1], place[name] = name, #path + 1
    for _, required in ipairs(dependencies[name] or {}) do
      local cycle = visit(required)
      if cycle then
        return cycle
      end
    end
    path[#path], place[name], finished[name] = nil, nil, true
  end
  for name in vim.spairs(dependencies) do
    local cycle = visit(name)
    if cycle then
      return cycle
    end
  end
end

local function between_folders(dependencies)
  local folders = {}
  for name, required in pairs(dependencies) do
    local folder = name:match("^[^.]+")
    folders[folder] = folders[folder] or {}
    for _, other in ipairs(required) do
      local target = other:match("^[^.]+")
      if target ~= folder and not vim.tbl_contains(folders[folder], target) then
        table.insert(folders[folder], target)
      end
    end
  end
  return folders
end

tests["the search finds a cycle"] = function()
  assert(find_cycle({ a = { "b" }, b = { "c" }, c = { "b" } }) == "b -> c -> b")
  assert(find_cycle({ a = { "b", "c" }, b = { "c" }, c = {} }) == nil)
end

tests["modules do not depend on each other in a circle"] = function()
  local cycle = find_cycle(read_dependencies(read_modules()))
  assert(not cycle, cycle)
end

tests["folders do not depend on each other in a circle"] = function()
  local cycle = find_cycle(between_folders(read_dependencies(read_modules())))
  assert(not cycle, cycle)
end

return tests
