local M = {}

local config_files = {
  ".prettierrc", ".prettierrc.json", ".prettierrc.json5", ".prettierrc.yaml", ".prettierrc.yml", ".prettierrc.toml",
  ".prettierrc.js", ".prettierrc.cjs", ".prettierrc.mjs", ".prettierrc.ts", ".prettierrc.cts", ".prettierrc.mts",
  "prettier.config.js", "prettier.config.cjs", "prettier.config.mjs",
  "prettier.config.ts", "prettier.config.cts", "prettier.config.mts",
}
local message_patterns = { "^%[error%] (.*%S)", "^(%a*Error.*%S)", "^(.*%S)" }

local function has_prettier_key(path)
  local ok, package = pcall(function()
    return vim.json.decode(vim.fn.readblob(path))
  end)
  return ok and type(package) == "table" and package.prettier ~= nil
end

function M.find_root(directory)
  return vim.fs.root(directory, function(name, parent)
    return vim.list_contains(config_files, name)
      or name == "package.json" and has_prettier_key(vim.fs.joinpath(parent, name))
  end)
end

function M.find_program(directory)
  local installed = vim.fs.find("node_modules/.bin/prettier", { upward = true, path = directory, limit = math.huge })
  return vim.iter(installed):find(function(path)
    return vim.fn.executable(path) == 1
  end) or "prettier"
end

function M.failure_message(result)
  local lines = vim.split(result.stderr:gsub(":\n%[error%] ", ": "), "\n", { plain = true })
  for _, pattern in ipairs(message_patterns) do
    for _, line in ipairs(lines) do
      local message = line:match(pattern)
      if message then
        return message
      end
    end
  end
  return result.signal ~= 0 and "stopped by signal " .. result.signal or "exit code " .. result.code
end

return M
