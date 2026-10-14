local import_tree = require("navigation.syntax.import_tree")
local language_traits = require("navigation.language_traits")
local sources = require("navigation.syntax.source")

local M = {}

local outside_functions = { max_start_depth = 3 }
local import_statements = {
  import_statement = true, import_from_statement = true, import_declaration = true, use_declaration = true,
}

local function last_go_segment(path)
  local package = path:gsub("/v%d+$", "")
  return package:match("[^/]+$"):gsub("%.v%d+$", "")
end

local function name_of_module(source, module)
  if source.language == "python" then
    return module:match("^[^.]+")
  elseif source.language == "go" then
    return (last_go_segment(module))
  end
end

local function from_captures(source, captured)
  local function text(capture)
    return captured[capture] and sources.text_of(source, captured[capture])
  end
  local module = text("module"):gsub("^[\"'`]", ""):gsub("[\"'`]$", "")
  return {
    module = module, name = text("name"), alias = text("alias"),
    wildcard = captured.wildcard ~= nil, default = captured.default ~= nil,
  }
end

local function add_binding(found, source, captured, binding)
  binding.local_name = binding.alias or binding.name or not binding.wildcard and name_of_module(source, binding.module) or nil
  if source.language == "python" and not binding.alias and not binding.name and not binding.wildcard then
    binding.whole_module, binding.module = binding.module, binding.local_name
  end
  binding.statement = captured.import
  binding.call = captured.call
  table.insert(found, binding)
end

local function read(source, row_ranges, options)
  local found, seen = {}, {}
  for _, captured in ipairs(sources.matches(source, "imports", row_ranges, options)) do
    local tree = captured.tree
    if tree and not seen[tree:id()] then
      seen[tree:id()] = true
      for _, binding in ipairs(import_tree.expand(sources.text_of(source, tree))) do
        add_binding(found, source, captured, binding)
      end
    elseif not tree then
      add_binding(found, source, captured, from_captures(source, captured))
    end
  end
  return found
end

function M.of_file(source)
  source.imports = source.imports or read(source, nil, outside_functions)
  return source.imports
end

function M.of_statement(source, statement)
  local row, _, end_row = statement:range()
  return read(source, { { row, end_row + 1 } })
end

local function named(bindings, name)
  return vim.iter(bindings):find(function(binding)
    return binding.local_name == name
  end)
end

function M.of_name(source, name)
  local at_top = named(M.of_file(source), name)
  if at_top or language_traits.of(source.language).imports_are_at_the_top then
    return at_top
  end
  return named(read(source, sources.rows_with(source, name)), name)
end

function M.at(source, name, place)
  local binding = place and M.of_name(source, name)
  local row, _, end_row = 0, 0, -1
  if binding then
    row, _, end_row = binding.statement:range()
  end
  return binding and row <= place.row and place.row <= end_row and binding or nil
end

function M.statement_around(node)
  while node and not import_statements[node:type()] do
    if node:type() == "export_statement" and node:field("source")[1] then
      return node
    end
    node = node:parent()
  end
  return node
end

function M.is_inside(node, statement)
  return statement:equal(node) or vim.treesitter.is_ancestor(statement, node)
end

return M
