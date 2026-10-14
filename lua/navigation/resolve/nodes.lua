local sources = require("navigation.syntax.source")

local M = {}

local name_fields = {
  attribute = "attribute", member_expression = "property", nested_identifier = "property", nested_type_identifier = "name",
  selector_expression = "field", qualified_type = "name", field_expression = "field", scoped_identifier = "name",
  scoped_type_identifier = "name", dot_index_expression = "field", method_index_expression = "method",
  navigation_expression = "suffix", navigation_suffix = "suffix",
}

local inner_fields = {
  call = "function", call_expression = "function", function_call = "name", new_expression = "constructor",
  composite_literal = "type", struct_expression = "name", generic_type = { "type", "name" }, generic_function = "function",
  type_assertion_expression = "type", union_type = 1, binary_operator = "left", optional_type = "wrapped",
  subscript = "value", subscript_expression = "object", index_expression = "operand", reference_type = "type", abstract_type = "trait", await = 1,
}

local first_child = {
  "parenthesized_expression", "await_expression", "non_null_expression", "try_expression", "reference_expression",
  "pointer_type", "parenthesized_type", "type", "type_annotation", "type_elem", "instance_expression", "constrained_type",
  "existential_type", "opaque_type", "unary_expression", "postfix_expression", "nullable_type", "dynamic_type",
}

local last_child = {
  "as_expression", "satisfies_expression", "stable_identifier", "stable_type_identifier", "user_type", "dotted_name",
}

local literals = {
  "string", "concatenated_string", "list", "dictionary", "set", "tuple", "integer", "float", "true", "false", "array",
  "template_string", "number", "regex", "interpreted_string_literal", "raw_string_literal", "string_literal",
  "integer_literal", "line_string_literal", "array_literal", "dictionary_literal", "list_comprehension",
  "slice_type", "map_type", "array_type", "dictionary_type", "interpolated_string_expression", "boolean_literal", "predefined_type", "primitive_type",
}

local element_fields = {
  slice_type = "element", array_type = "element", map_type = "value", channel_type = "value", dictionary_type = "last",
}

local indexing = { index_expression = true, subscript = true, subscript_expression = true }

local transparent = {}
for _, name in ipairs({
  "Annotated", "Arc", "Box", "ClassVar", "Final", "Mutex", "Option", "Optional", "Partial", "Promise", "Rc", "Readonly", "Ref",
  "RefCell", "RefMut", "Required", "Result", "Type", "type",
}) do
  transparent[name] = true
end

local is_first_child, is_last_child, is_literal = {}, {}, {}
for types, set in pairs({ [first_child] = is_first_child, [last_child] = is_last_child, [literals] = is_literal }) do
  for _, type in ipairs(types) do
    set[type] = true
  end
end

function M.is_literal(node)
  return is_literal[node:type()] == true
end

function M.is_indexing(node)
  return indexing[node:type()] == true
end

function M.is_call(node)
  return node:type() == "call" or node:type() == "call_expression" or node:type() == "function_call"
end

local function child_in(node, fields)
  if fields == 1 then
    return node:named_child(0)
  end
  for _, field in ipairs(type(fields) == "table" and fields or { fields }) do
    if node:field(field)[1] then
      return node:field(field)[1]
    end
  end
  return node:named_child(0)
end

function M.is_called(node)
  local outer = node:parent()
  while outer and name_fields[outer:type()] do
    node, outer = outer, outer:parent()
  end
  return outer and M.is_call(outer) and M.inner(nil, outer):equal(node)
end

local function last_child_of(node)
  return node:named_child(node:named_child_count() - 1)
end

local function wrapped_type(source, node)
  local name = child_in(node, inner_fields[node:type()])
  if not name or not transparent[sources.text_of(source, name):match("[%w_]*$")] then
    return name
  end
  local arguments = last_child_of(node)
  return arguments and not arguments:equal(name) and arguments:named_child(0) or name
end

local function is_generic(node)
  return node:type() == "generic_type" or node:type() == "subscript"
end

local function last_argument(node)
  local arguments = last_child_of(node)
  local is_list = arguments and arguments:type():find("^type_") and arguments:named_child_count() > 0
  return is_list and last_child_of(arguments) or arguments
end

function M.element_type(source, node)
  while node do
    local field = element_fields[node:type()]
    if field then
      return node:field(field)[1] or last_child_of(node)
    elseif is_generic(node) and wrapped_type(source, node):equal(child_in(node, inner_fields[node:type()])) then
      return last_argument(node)
    end
    local inner = M.inner(source, node)
    node = inner and not inner:equal(node) and inner or nil
  end
end

function M.inner(source, node)
  local type = node:type()
  if is_generic(node) then
    return wrapped_type(source, node)
  elseif inner_fields[type] then
    return child_in(node, inner_fields[type])
  elseif is_first_child[type] then
    return node:named_child(0)
  elseif is_last_child[type] or name_fields[type] then
    return M.name_in(node)
  end
end

function M.name_in(node)
  local type = node:type()
  if name_fields[type] then
    local inner = node:field(name_fields[type])[1]
    return inner and M.name_in(inner)
  elseif is_last_child[type] then
    return last_child_of(node)
  end
  return node
end

return M
