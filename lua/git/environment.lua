local M = {}

local inherited_variables = {
  "GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_PREFIX", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY",
  "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE", "GIT_OPTIONAL_LOCKS", "GIT_LITERAL_PATHSPECS",
}

function M.clean()
  local environment = vim.fn.environ()
  for _, name in ipairs(inherited_variables) do
    environment[name] = nil
  end
  return environment
end

return M
