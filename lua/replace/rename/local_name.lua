local occurrences = require("occurrences")

local M = {}

local reasons = {
  file = "is visible outside this file",
  imported = "comes from another file",
  member = "is a field or a method",
  unresolved = "is not defined in this file",
  language = "is a part of the language",
  unknown_scope = "is in a file whose scopes are not known",
  other = "is not a local variable",
}
local import_statements = {
  import_statement = true, import_from_statement = true, import_declaration = true, use_declaration = true,
}
local aliases = {
  aliased_import = true, use_as_clause = true, arrow_renamed_identifier = true, as_renamed_identifier = true,
  import_clause = true, namespace_import = true,
}
local keeps_names_in_file = { lua = true, javascript = true, typescript = true, tsx = true }

local function ancestor(node, types)
  while node and not types[node:type()] do
    node = node:parent()
  end
  return node
end

local function is_imported(node)
  local parent = node:parent()
  if not ancestor(node, import_statements) or aliases[parent:type()] then
    return false
  end
  return #parent:field("alias") == 0
end

local function is_exported(name, definition_node, scope)
  local export = ancestor(definition_node, { export_statement = true })
  if export and select(3, export:start()) >= scope.start then
    return true
  end
  return vim.iter(name.symbol.places):any(function(place)
    return ancestor(name:node_at(place), { export_specifier = true }) ~= nil
  end)
end

local function is_item_of_module(node)
  local item = node:parent()
  local container = item and item:parent()
  return container ~= nil and container:type() == "declaration_list"
end

local Name = {}
Name.__index = Name

function Name:node_at(place)
  return self.root:named_descendant_for_range(place.row, place.column, place.row, place.end_column)
end

function Name:is_used_as_variable(text)
  return self.resolver:is_variable_in(self.scope, text)
end

local function reach_outside(name)
  local symbol = name.symbol
  if type(symbol.reach) == "string" and symbol.reach ~= "local" and symbol.reach ~= "file" then
    return reasons[symbol.reach] and symbol.reach or "other"
  elseif #symbol.definitions == 0 then
    return "language"
  elseif symbol.reach == "file" and not keeps_names_in_file[name.language] then
    return "file"
  end
  for _, definition in ipairs(symbol.definitions) do
    local node, scope = name:node_at(definition), name.resolver:scope_of(definition)
    if is_imported(node) then
      return "imported"
    elseif is_exported(name, node, scope) or name.language == "rust" and is_item_of_module(node) then
      return "file"
    end
  end
end

function M.find(buf, row, column)
  local resolver = occurrences.resolver(buf)
  if not resolver then
    return nil, reasons.unknown_scope
  end
  local symbol = resolver:symbol_at(row, column)
  if not symbol then
    return nil, reasons.other
  end
  local parser = vim.treesitter.get_parser(buf)
  local name = setmetatable({
    buf = buf, symbol = symbol, resolver = resolver, language = parser:lang(), root = parser:parse()[1]:root(),
  }, Name)
  local reach = reach_outside(name)
  if reach then
    return nil, reasons[reach]
  end
  name.scope = resolver:scope_of(symbol.definitions[1])
  return name
end

return M
