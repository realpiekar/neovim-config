local M = {}

local searched_bytes, small_file, longest_written_line, most_dense_marks = 20000, 5000, 300, 0.01
local generated_notes = { "\n[^%w\n]*Code generated [^\n]*DO NOT EDIT", "\n[^%w\n]*@generated" }
local test_folders = {
  test = true, tests = true, testing = true, testdata = true, spec = true, specs = true, fixtures = true, e2e = true,
  __tests__ = true, __mocks__ = true,
}
local test_names = {
  "^test_", "^tests?%.%w+$", "^conftest%.py$", "[_.-]tests?%.%w+$", "[_.-]spec%.%w+$",
  "%l%d*Tests?%.%w+$", "%l%d*Spec%.%w+$",
}

function M.is_test(path)
  local name = path:match(".*/(.*)") or path
  for _, pattern in ipairs(test_names) do
    if name:find(pattern) then
      return true
    end
  end
  for folder in path:gmatch("([^/]+)/") do
    if test_folders[folder] or folder:find("%lTests?$") then
      return true
    end
  end
  return false
end

local function is_minified(source)
  local searched = source:sub(1, searched_bytes)
  local dense_marks = 0
  for line in searched:gmatch("[^\n]+") do
    if #line > longest_written_line then
      local _, marks = line:gsub("[;{}]", "")
      dense_marks = dense_marks + marks
    end
  end
  return #source > small_file and dense_marks > #searched * most_dense_marks
end

function M.is_generated(source)
  local head = "\n" .. source:sub(1, 2000)
  return vim.iter(generated_notes):any(function(note)
    return head:find(note) ~= nil
  end) or is_minified(source)
end

return M
