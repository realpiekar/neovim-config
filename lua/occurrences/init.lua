local leaves = require("occurrences.leaves")
local names = require("occurrences.names")
local resolver = require("occurrences.resolver")

local api = vim.api
local M = {}
local queries = {}
local read_buffers = {}

local function query_for(language)
  if queries[language] == nil then
    local ok, query = pcall(vim.treesitter.query.get, language, "references")
    if not ok then
      vim.notify(("The references query for %s does not fit its parser: %s"):format(language, query), vim.log.levels.WARN)
    end
    queries[language] = ok and query or false
  end
  return queries[language]
end

local function read(buf, parser)
  local language = parser:lang()
  local tree = parser:parse()[1]
  if not tree then
    return nil
  end
  local query = query_for(language)
  if query then
    local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
    return resolver.new(names.read({ text = buf, lines = lines, root = tree:root(), language = language }, query))
  end
  return leaves.read(buf, tree:root(), language)
end

local function forget_with_buffer(buf)
  api.nvim_create_autocmd("BufUnload", {
    buffer = buf,
    once = true,
    callback = function()
      read_buffers[buf] = nil
    end,
  })
end

local function symbols_of(buf)
  local parser = vim.treesitter.get_parser(buf, nil, { error = false })
  if not parser then
    return nil
  end
  local tick = api.nvim_buf_get_changedtick(buf)
  local known = read_buffers[buf]
  if not known then
    forget_with_buffer(buf)
  end
  if not known or known.tick ~= tick or known.language ~= parser:lang() then
    known = { tick = tick, language = parser:lang(), symbols = read(buf, parser) }
    read_buffers[buf] = known
  end
  return known.symbols
end

function M.resolver(buf)
  local symbols = symbols_of(buf)
  return symbols and symbols.symbol_at and symbols or nil
end

function M.find(buf, row, column)
  local symbols = symbols_of(buf)
  return symbols and symbols:find(row, column)
end

function M.in_rows(source, row_ranges)
  local query = query_for(source.language)
  return query and resolver.new(names.read(source, query, row_ranges)) or nil
end

return M
