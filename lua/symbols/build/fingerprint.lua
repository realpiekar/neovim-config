local languages = require("symbols.languages")
local disk = require("symbols.store.disk")
local M = {}

local own_folders = { "lua/symbols", "scripts/symbols" }

local function describe_parser(language)
  local parser = vim.api.nvim_get_runtime_file("parser/" .. language .. ".*", false)[1]
  local stat = parser and vim.uv.fs_stat(parser)
  return stat and ("%s %d %d"):format(language, stat.size, stat.mtime.sec)
end

local function read_queries(language)
  return vim.tbl_map(disk.read, vim.treesitter.query.get_files(language, "definitions"))
end

local function read_own_code()
  local code = {}
  for _, folder in ipairs(own_folders) do
    local path = vim.api.nvim_get_runtime_file(folder, false)[1]
    local files = vim.fs.find(function(name)
      return vim.endswith(name, ".lua")
    end, { path = path, type = "file", limit = math.huge })
    table.sort(files)
    vim.list_extend(code, vim.tbl_map(disk.read, files))
  end
  return code
end

function M.compute()
  local parts, available = {}, {}
  for _, language in ipairs(languages.all) do
    local parser = describe_parser(language)
    if parser then
      available[language] = true
      table.insert(parts, parser)
      vim.list_extend(parts, read_queries(language))
    end
  end
  vim.list_extend(parts, read_own_code())
  return vim.fn.sha256(table.concat(parts, "\0")), available
end

return M
