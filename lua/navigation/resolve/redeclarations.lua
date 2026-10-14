local language_traits = require("navigation.language_traits")

local M = {}

local function node_at(source, place)
  return source.root:named_descendant_for_range(place.row, place.column, place.row, place.end_column)
end

local function shares_declaration(definition, node)
  local parent = definition:parent()
  while parent and not vim.treesitter.is_ancestor(parent, node) do
    parent = parent:parent()
  end
  local type = parent and parent:type() or ""
  return type == "let_declaration" or type == "assignment_statement" or type == "property_declaration"
end

function M.visible_definition(source, node, places)
  local row, column = node:start()
  local is_declared_again = language_traits.of(source.language).names_are_declared_again
  local chosen = places[1]
  for _, place in ipairs(is_declared_again and places or {}) do
    local is_before = place.row < row or place.row == row and place.column <= column
    local definition = is_before and node_at(source, place)
    if definition and (definition:equal(node) or not shares_declaration(definition, node)) then
      chosen = place
    end
  end
  return node_at(source, chosen)
end

return M
