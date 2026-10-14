local arguments = require("navigation.resolve.arguments")
local candidates = require("navigation.resolve.candidates")
local companions = require("navigation.resolve.companions")
local imports = require("navigation.syntax.imports")
local kinds = require("symbols.kinds")
local language_traits = require("navigation.language_traits")
local members = require("navigation.resolve.members")
local module_names = require("navigation.resolve.module_names")
local nodes = require("navigation.resolve.nodes")
local owners = require("navigation.resolve.owners")
local rank = require("navigation.resolve.rank")
local redeclarations = require("navigation.resolve.redeclarations")
local scopes = require("navigation.syntax.scopes")
local sources = require("navigation.syntax.source")
local unbound = require("navigation.resolve.unbound")

local M = {}

local assigned_kinds = { constant = true, field = true, variable = true }

function M.spelled(source, node)
  return (sources.text_of(source, node):gsub("^[`$]", ""):gsub("`$", ""))
end

local function candidate_at(source, node, text, found)
  local row, column, _, end_column = node:range()
  local container = found and found.container and scopes.plain_type(sources.text_of(source, found.container))
  if found and not container then
    local around = scopes.types_around(source, node)[1]
    container = around and scopes.plain_type(sources.text_of(source, around.name))
  end
  return candidates.at(source.path, row, column, end_column, {
    kind = found and found.kind or "variable", name = text, container = container, tier = rank.PROVEN, is_here = true,
  })
end

function M.receiver_of(source, node)
  for _, captured in ipairs(sources.matches(source, "types", sources.row_of(node))) do
    if captured.member and captured.member:equal(node) then
      return captured.receiver
    end
  end
end

local function is_module_declaration(node)
  local outer = node:parent()
  return outer and outer:type() == "mod_item" and not outer:field("body")[1]
end

local function declared_module(context, source, text)
  return { candidates = { module_names.file_candidate(context, context:locate(source, "self." .. text)) } }
end

local of_binding

local function objects_called(context, source, path)
  local outer, name = path:match("^(.+)%.([%w_]+)$")
  if outer then
    return of_binding(context, source, { module = outer, name = name }).candidates
  end
  local types = vim.tbl_filter(function(definition)
    return kinds.is_type(definition.kind) and definition.container == ""
  end, context:definitions(path, source.language))
  return rank.order(source.path, rank.with_tier(types, function(definition)
    return rank.tier_by_place(source, definition)
  end))
end

function of_binding(context, source, binding)
  local found = module_names.of_binding(context, source, binding)
  if found.candidates[1] or not language_traits.of(source.language).members_need_no_receiver then
    return found
  end
  local objects = objects_called(context, source, binding.module)
  if binding.name and objects[1] then
    objects = members.find_certain(context, source, binding.name, {
      { type = objects[1].name, path = objects[1].path, kind = "object" },
    })
  end
  return objects[1] and { candidates = objects } or found
end

local function in_this_file(context, source, node, text, symbol)
  local definition = redeclarations.visible_definition(source, node, companions.places_meant(source, node, symbol.definitions))
  if is_module_declaration(definition) then
    return declared_module(context, source, text)
  end
  if imports.statement_around(definition) or language_traits.of(source.language).modules_are_assigned then
    local binding = imports.of_name(source, text)
    if binding and imports.is_inside(definition, binding.statement) and not definition:equal(node) then
      return of_binding(context, source, binding)
    end
  end
  return { candidates = { candidate_at(source, definition, text, scopes.definition_at(source, definition)) }, is_local = symbol.reach == "local" }
end

local function imported(context, source, node, text, statement)
  for _, binding in ipairs(imports.of_statement(source, statement)) do
    if binding.name == text or binding.alias == text then
      return of_binding(context, source, binding)
    end
    local path = module_names.text_before(source, node, binding.whole_module or binding.module)
    if path then
      local found = of_binding(context, source, { module = path })
      found.outside = source.language ~= "scala" and found.outside or nil
      return found
    end
  end
  return { candidates = {} }
end

local function own_definition(source, node, text)
  local is_signature = node:parent():type() == "property_signature"
  local found = scopes.definition_at(source, node) or is_signature and { kind = "property" }
  return found and candidate_at(source, node, text, found)
end

local function without_receiver(context, source, node, text)
  local itself = own_definition(source, node, text)
  if itself and not assigned_kinds[itself.kind] then
    return { candidates = { itself } }
  end
  local symbol, binding = context:symbol_at(source, text, node)
  local reach = symbol and symbol.reach
  if binding and reach ~= "label" then
    return of_binding(context, source, binding)
  elseif reach == "member" and itself then
    return { candidates = { itself } }
  elseif (reach == "local" or reach == "file") and symbol.definitions[1] then
    return in_this_file(context, source, node, text, symbol)
  elseif reach == "label" or node:parent():type() == "jsx_attribute" then
    return arguments.find(context, source, node, text)
  end
  local found = unbound.find(context, source, node, text)
  if not found.candidates[1] and reach == "member" then
    local is_declared_here = symbol.definitions[1] and not itself
    return is_declared_here and in_this_file(context, source, node, text, symbol) or members.find(context, source, text, {})
  end
  return found
end

local function look_up(context, source, node)
  local text = M.spelled(source, node)
  local statement = imports.statement_around(node)
  if statement then
    return imported(context, source, node, text, statement)
  end
  local outer = node:parent() and node:parent():type()
  if outer == "package_identifier" then
    return { candidates = {} }
  elseif is_module_declaration(node) then
    return declared_module(context, source, text)
  end
  if outer == "prefix_expression" and sources.text_of(source, node:parent()):sub(1, 1) == "." then
    return members.find_static(context, source, text)
  end
  local receiver = M.receiver_of(source, node)
  if not receiver then
    return without_receiver(context, source, node, text)
  end
  local itself = own_definition(source, node, text)
  if itself and not assigned_kinds[itself.kind] then
    return { candidates = { itself } }
  end
  local known_owners = owners.of(context, source, receiver)
  if context.gave_up and context.asked and not node:equal(context.asked) then
    return { candidates = {} }
  end
  return members.find(context, source, text, known_owners, nodes.is_called(node))
end

function M.find(context, source, node)
  local row, column = node:start()
  local key = table.concat({ source.path, row, column }, "\0")
  if not context.found[key] and context:may_go_deeper() then
    context.found[key] = { candidates = {} }
    local found = look_up(context, source, node)
    found.candidates = companions.candidates_meant(context, source, node, found.candidates)
    context.found[key] = found
  end
  return context.found[key] or { candidates = {} }
end

return M
