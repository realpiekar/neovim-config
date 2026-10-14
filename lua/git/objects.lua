local M = { missing_mode = "000000", symlink_mode = "120000", submodule_mode = "160000" }

local empty_trees = {
  [40] = "4b825dc642cb6eb9a060e54bf8d69288fbee4904",
  [64] = "6ef19b41225c5369f1c104d45d8d85efa9b057b53b14b4b9b939dd74decc5321",
}

function M.empty_tree(hash)
  return empty_trees[#hash]
end

return M
