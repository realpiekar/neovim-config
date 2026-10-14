local M = {}

local groups = { source = 1, test = 2, generated = 3 }
local generated_names = {
  "%.lock$", "^package%-lock%.json$", "^pnpm%-lock%.yaml$", "^npm%-shrinkwrap%.json$", "^go%.sum$", "%.min%.%w+$",
  "%.map$", "%.snap$", "%.generated%.", "%.gen%.", "%.bundle%.", "_pb2%.py$", "%.pb%.%w+$",
}
local test_names = { "[._-]tests?%.", "[._-]spec%.", "^tests?[._-]", "[._-]test_" }
local test_types = { "%l%u?Tests?%.%w+$", "%lSpec%.%w+$", "%lIT%.%w+$" }
local generated_folders, test_folders = {}, {}
for folder in ("dist vendor node_modules third_party generated __generated__ __snapshots__"):gmatch("%S+") do
  generated_folders[folder] = true
end
for folder in ("test tests __tests__ spec specs e2e cypress fixtures __mocks__ __fixtures__ testdata"):gmatch("%S+") do
  test_folders[folder] = true
end

local function matches(name, patterns)
  return vim.iter(patterns):any(function(pattern)
    return name:find(pattern) ~= nil
  end)
end

function M.group(path)
  local name = path:match("[^/]*$")
  local in_test_folder = false
  for folder in path:sub(1, -#name - 1):lower():gmatch("[^/]+") do
    if generated_folders[folder] then
      return groups.generated
    end
    in_test_folder = in_test_folder or test_folders[folder]
  end
  if matches(name:lower(), generated_names) then
    return groups.generated
  end
  local is_test = in_test_folder or matches(name:lower(), test_names) or matches(name, test_types)
  return is_test and groups.test or groups.source
end

local function sort_key(path)
  return M.group(path) .. path:lower():gsub("/", "\1")
end

function M.sort(files)
  local keys = {}
  for _, file in ipairs(files) do
    keys[file] = sort_key(file.path)
  end
  table.sort(files, function(one, other)
    return keys[one] < keys[other]
  end)
  return files
end

function M.source_and_other(files)
  local source, other = {}, {}
  for _, file in ipairs(files) do
    table.insert(M.group(file.path) == groups.source and source or other, file)
  end
  return source, other
end

function M.sort_by_place(files, paths)
  local places = {}
  for place, path in ipairs(paths) do
    places[path] = place
  end
  table.sort(files, function(one, other)
    return places[one.path] < places[other.path]
  end)
  return files
end

return M
