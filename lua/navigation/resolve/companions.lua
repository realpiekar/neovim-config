local imports = require("navigation.syntax.imports")
local kinds = require("symbols.kinds")
local language_traits = require("navigation.language_traits")
local nodes = require("navigation.resolve.nodes")
local scopes = require("navigation.syntax.scopes")

local M = {}

local function is_called(node)
  local outer = node:parent()
  return nodes.is_called(outer:type() == "generic_function" and outer or node)
end

local function is_before_dot(node)
  while node and not node:next_sibling() do
    node = node:parent()
  end
  return node ~= nil and node:next_sibling():type() == "."
end

local function wants_object(source, node)
  if not language_traits.of(source.language).types_have_companions then
    return nil
  elseif node:type() == "type_identifier" then
    return false
  elseif is_before_dot(node) then
    return true
  elseif not imports.statement_around(node) and not is_called(node) then
    return true
  end
end

local function is_wanted(kind, is_object)
  return kinds.is_type(kind) and (kind == "object") == is_object
end

function M.places_meant(source, node, places)
  local is_object = places[2] and wants_object(source, node)
  local meant = is_object ~= nil and vim.tbl_filter(function(place)
    local name = source.root:named_descendant_for_range(place.row, place.column, place.row, place.end_column)
    local definition = scopes.definition_at(source, name)
    return definition and is_wanted(definition.kind, is_object)
  end, places) or {}
  return meant[1] and meant or places
end

local function companion(context, source, candidate, is_object)
  return vim.iter(context:definitions(candidate.name, source.language)):find(function(definition)
    return is_wanted(definition.kind, is_object) and definition.path == candidate.path
      and definition.container == candidate.container
  end)
end

function M.candidates_meant(context, source, node, candidates)
  local is_object = candidates[1] and wants_object(source, node)
  if is_object == nil then
    return candidates
  end
  return vim.tbl_map(function(candidate)
    local is_other = not candidate.is_here and is_wanted(candidate.kind, not is_object)
    local meant = is_other and companion(context, source, candidate, is_object)
    return meant and vim.tbl_extend("force", meant, { tier = candidate.tier }) or candidate
  end, candidates)
end

local function is_declared_in_object(context, definition)
  local source = context:source(definition.path)
  local name = source and source.root:named_descendant_for_range(
    definition.row, definition.column, definition.row, definition.end_column)
  local around = name and scopes.types_around(source, name)[1]
  return around ~= nil and around.kind == "object"
end

function M.members_declared_in(context, definitions, owner_kind)
  if not owner_kind or not definitions[2] then
    return definitions
  end
  local meant = vim.tbl_filter(function(definition)
    local has_companions = language_traits.of(definition.language).types_have_companions
    return not has_companions or is_declared_in_object(context, definition) == (owner_kind == "object")
  end, definitions)
  return meant[1] and meant or definitions
end

return M
