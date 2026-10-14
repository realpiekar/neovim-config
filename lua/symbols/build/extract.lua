local kinds = require("symbols.kinds")
local scopes = require("symbols.build.scopes")
local M = {}

local longest_name, most_open_matches = 200, 4096
local quotes = { ['"'] = true, ["'"] = true, ["`"] = true, ["["] = true }
local queries = {}

local function query_for(language)
  if queries[language] == nil then
    local ok, query = pcall(function()
      return vim.treesitter.language.add(language) and vim.treesitter.query.get(language, "definitions")
    end)
    queries[language] = ok and query or false
  end
  return queries[language]
end

local function syntax_root(source, language)
  local parser = vim.treesitter.get_string_parser(source, language, { injections = { [language] = "" } })
  return parser:parse()[1]:root()
end

local function container_name(text)
  return (text:gsub("%b<>", ""):gsub("%b[]", ""):gsub("[%w_]+::", ""):gsub("[%c%s*&\"'`]", ""):sub(1, longest_name))
end

local function read_name(node, source)
  local name = vim.treesitter.get_node_text(node, source)
  local row, column, from = node:start()
  if quotes[name:sub(1, 1)] and #name > 2 then
    name, column, from = name:sub(2, -2), column + 1, from + 1
  end
  if name ~= "" and #name <= longest_name and not name:find("%c") then
    return { name = name, row = row, column = column, from = from }
  end
end

local function read_match(query, match, source)
  local captured = {}
  for id, nodes in pairs(match) do
    local capture = query.captures[id]
    local kind = capture:match("^definition%.(.+)")
    if kind then
      captured.kind, captured.node = kind, nodes[1]
    else
      captured[capture] = nodes[1]
    end
  end
  captured.source = source
  return captured
end

local function scope(node, name, is_type, is_object)
  local _, _, from, _, _, to = node:range(true)
  return { from = from, to = to, name = name, is_type = is_type, is_object = is_object }
end

local function add_scopes(found, captured)
  if captured["local"] then
    table.insert(found.scopes, scope(captured["local"]))
  end
  if captured.exposed then
    found.exposed[scope(captured.exposed).from] = true
  end
  if captured.scope then
    local text = vim.treesitter.get_node_text(captured["scope.name"], captured.source)
    table.insert(found.scopes, scope(captured.scope, container_name(text), true))
  end
end

local function add_definition(found, captured, pattern, member)
  local name = captured.name and read_name(captured.name, captured.source)
  local known = name and found.names[name.from]
  if not name or known and known.pattern <= pattern then
    return
  end
  local definition = vim.tbl_extend("error", name, { kind = captured.kind, pattern = pattern, member = member })
  if captured.kind then
    definition.span = scope(captured.node, name.name, kinds.is_type(captured.kind), captured.kind == "object")
  end
  if captured.container then
    definition.container = container_name(vim.treesitter.get_node_text(captured.container, captured.source))
  end
  found.names[name.from] = definition
end

local function collect(source, language, query)
  local found = { names = {}, scopes = {}, exposed = {} }
  local options = { all = true, match_limit = most_open_matches }
  for pattern, match, metadata in query:iter_matches(syntax_root(source, language), source, 0, -1, options) do
    local captured = read_match(query, match, source)
    add_scopes(found, captured)
    add_definition(found, captured, pattern, metadata.member ~= nil)
  end
  return found
end

function M.definitions(source, language, options)
  local query = query_for(language)
  if not query then
    return {}
  end
  local found = collect(source, language, query)
  local definitions = vim.tbl_filter(function(definition)
    return definition.kind ~= nil
  end, vim.tbl_values(found.names))
  local closed_scopes = vim.tbl_filter(function(candidate)
    return candidate.name or not found.exposed[candidate.from]
  end, found.scopes)
  return scopes.resolve(definitions, closed_scopes, options and options.keeps_local_functions)
end

return M
