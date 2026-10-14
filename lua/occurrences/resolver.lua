local regions = require("occurrences.regions")

local M = {}

local Resolver = {}
Resolver.__index = Resolver

local definitions = {
  definition = true, ["definition.function"] = true, ["definition.member"] = true, ["definition.outer"] = true,
}
local redirects = { ["name.global"] = true, ["name.outer"] = true }
local variables = vim.tbl_extend("error", { name = true }, definitions, redirects)
local type_scopes = { ["scope.class"] = true, ["scope.type"] = true }

local function link_types(file, tree)
  local types = {}
  for _, mention in ipairs(file.types) do
    local scope = regions.scope_of(tree:at(mention.start))
    local name = file.at[mention.start]
    if name and mention.kind == "type.name" then
      scope.type_name = name.text
    elseif name then
      scope.bases = scope.bases or {}
      table.insert(scope.bases, name.text)
    end
  end
  for _, region in ipairs(tree.regions) do
    local declared = region.kind == "scope.type" and regions.scope_of(region.parent)
    if declared and declared.type_name then
      types[declared.type_name] = types[declared.type_name] or {}
      table.insert(types[declared.type_name], { body = region, scope = declared, bases = declared.bases or {} })
      region.type_name = declared.type_name
    end
  end
  return types
end

function M.new(file)
  local tree = regions.build(file.regions)
  return setmetatable({ file = file, tree = tree, types = link_types(file, tree), symbols = {} }, Resolver)
end

local function function_scope(region)
  while region.kind ~= "scope.function" do
    region = region.parent
  end
  return region
end

function Resolver:defining_scope(name)
  local region = self.tree:at(name.start)
  local from = 0
  while region.kind == "declaration" or region.kind == "outside" do
    from = region.kind == "declaration" and region.finish or from
    region = region.parent
  end
  if name.kind == "definition.outer" then
    region = regions.scope_of(region.parent) or region
  elseif name.kind == "definition.function" then
    region = function_scope(region)
  end
  return region, name.visible_from or from
end

function Resolver:scope_of(definition)
  local name = vim.iter(self.file.rows[definition.row]):find(function(name)
    return name.column == definition.column
  end)
  return (self:defining_scope(name))
end

function Resolver:is_variable_in(scope, text)
  return vim.iter(self.file.spelled[text] or {}):any(function(name)
    return variables[name.kind] ~= nil and name.start >= scope.start and name.start < scope.finish
  end)
end

local function define(found, scope, from, key)
  local known = found.definitions[scope]
  if known then
    known.from = math.min(known.from, from)
  else
    found.definitions[scope] = { from = from, key = key }
  end
end

function Resolver:collect_definitions(found, name)
  if name.kind == "member" and name.write then
    found.has_member = true
  elseif definitions[name.kind] then
    local scope, from = self:defining_scope(name)
    local is_member = type_scopes[scope.kind] or name.kind == "definition.member"
    if not found.redirects[scope] then
      define(found, scope, from, is_member and "member" or scope)
      found.has_member = found.has_member or is_member
    end
  end
end

function Resolver:definitions_of(text)
  local found = { definitions = {}, redirects = {}, has_member = false }
  for _, region in ipairs(self.file.implicit[text] or {}) do
    define(found, region, 0, region)
  end
  for _, name in ipairs(self.file.spelled[text]) do
    if redirects[name.kind] then
      found.redirects[regions.scope_of(self.tree:at(name.start))] = name.kind
    end
  end
  for _, name in ipairs(self.file.spelled[text]) do
    self:collect_definitions(found, name)
  end
  return found
end

function Resolver:key_in_type(found, type_name, seen)
  if seen[type_name] then
    return nil
  end
  seen[type_name] = true
  local inherited
  for _, declared in ipairs(self.types[type_name] or {}) do
    local definition = found.definitions[declared.body] or found.definitions[declared.scope]
    if definition then
      return definition.key
    end
    for _, base in ipairs(declared.bases) do
      inherited = inherited or self:key_in_type(found, base, seen) == "member" and "member"
    end
  end
  return inherited
end

function Resolver:key_in(found, scope, position, nested)
  local definition = found.definitions[scope]
  if definition and definition.from <= position and not (nested and scope.kind == "scope.class") then
    return definition.key
  elseif scope.type_name then
    return self:key_in_type(found, scope.type_name, {})
  end
end

function Resolver:look_up(found, name)
  local root = self.tree.root
  local scope = regions.scope_of(self.tree:at(name.start))
  local nested = false
  while scope do
    local redirect = found.redirects[scope]
    local key = not redirect and self:key_in(found, scope, name.start, nested)
    if key then
      return key
    end
    nested = true
    scope = redirect == "name.global" and scope ~= root and root or regions.scope_of(scope.parent)
  end
  return "unresolved"
end

function Resolver:key_of(found, name)
  if name.kind == "label" then
    return found.has_member and "member" or "label"
  elseif not variables[name.kind] then
    return name.kind
  elseif definitions[name.kind] then
    local scope = self:defining_scope(name)
    if found.definitions[scope] then
      return found.definitions[scope].key
    end
  end
  return self:look_up(found, name)
end

function Resolver:reach_of(key)
  if type(key) == "string" then
    return key
  end
  return key == self.tree.root and "file" or "local"
end

function Resolver:resolve(text)
  local found = self:definitions_of(text)
  local by_key, by_name = {}, {}
  for _, name in ipairs(self.file.spelled[text]) do
    local key = self:key_of(found, name)
    if key ~= "none" then
      local symbol = by_key[key] or { text = text, reach = self:reach_of(key), places = {}, definitions = {} }
      by_key[key], by_name[name] = symbol, symbol
      local place = {
        row = name.row, column = name.column, end_column = name.end_column, write = name.write and name.kind ~= "label",
      }
      table.insert(symbol.places, place)
      if definitions[name.kind] then
        table.insert(symbol.definitions, place)
      end
    end
  end
  return by_name
end

function Resolver:symbol_at(row, column)
  for _, name in ipairs(self.file.rows[row] or {}) do
    if name.column <= column and column < name.end_column then
      self.symbols[name.text] = self.symbols[name.text] or self:resolve(name.text)
      return self.symbols[name.text][name]
    end
  end
end

function Resolver:symbols_spelled(text)
  if self.file.spelled[text] then
    self.symbols[text] = self.symbols[text] or self:resolve(text)
  end
  return self.symbols[text] or {}
end

function Resolver:find(row, column)
  local symbol = self:symbol_at(row, column)
  return symbol and symbol.places or {}
end

return M
