local scopes = require("navigation.syntax.scopes")

local M = {}

local shown_from_top = 30
local whole_statement = {
  assignment = true, const_declaration = true, decorated_definition = true, export_statement = true, expression_statement = true,
  lexical_declaration = true, local_declaration = true, type_declaration = true, var_declaration = true, variable_declaration = true,
}

local function rows_of(node)
  local first, _, last, last_column = node:range()
  return first, last_column == 0 and last > first and last - 1 or last
end

local function outermost(node)
  local parent = node:parent()
  while parent and whole_statement[parent:type()] do
    node, parent = parent, parent:parent()
  end
  return node
end

local function belongs_to_next(node)
  local type = node:type()
  return type:find("comment") ~= nil or type:find("attribute") ~= nil or type:find("annotation") ~= nil or type == "decorator"
end

local function first_row_with_notes(source, first)
  local row = first
  while row > 0 and source.lines[row]:find("%S") do
    local column = #source.lines[row]:match("^%s*")
    local node = source.root:named_descendant_for_range(row - 1, column, row - 1, column + 1)
    while node and not belongs_to_next(node) do
      node = node:parent()
    end
    local above = node and node:start()
    if not above or above >= row or source.lines[above + 1]:sub(1, select(2, node:start())):find("%S") then
      return row
    end
    row = above
  end
  return row
end

function M.of(source, place)
  if place.kind == "file" or not source.root then
    return place.row, math.min(place.row + shown_from_top, #source.lines) - 1
  end
  local name = source.root:named_descendant_for_range(place.row, place.column, place.row, place.end_column)
  local found = scopes.definition_at(source, name)
  local first, last = rows_of(outermost(found and found.span or name))
  return first_row_with_notes(source, first), last
end

return M
