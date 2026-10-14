local tests = {}
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2))))

tests["every Lua file compiles"] = function()
  local files = vim.fs.find(function(name)
    return name:find("%.lua$") ~= nil
  end, { path = root, type = "file", limit = math.huge })
  assert(#files > 50, "only " .. #files .. " files were found")
  for _, file in ipairs(files) do
    assert(loadfile(file))
  end
end

return tests
