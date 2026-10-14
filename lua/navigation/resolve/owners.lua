local expressions = require("navigation.resolve.expressions")
local imports = require("navigation.syntax.imports")
local language_traits = require("navigation.language_traits")
local nodes = require("navigation.resolve.nodes")
local rank = require("navigation.resolve.rank")
local sources = require("navigation.syntax.source")
local type_places = require("navigation.resolve.type_places")

local M = {}

local own_names = { self = true, cls = true, this = true, Self = true, ["@self"] = true }
local built_in = "a built-in type"

local function of_type_name(context, source, node, candidate)
  local name, is_literal = expressions.deciding_name(source, node)
  local text = name and sources.text_of(source, name)
  if not name then
    return expressions.written_in_quotes(source, node) or is_literal and { outside = built_in } or nil
  elseif own_names[text] then
    local owner = rank.owner_name(candidate)
    return owner ~= "" and { type = owner, path = candidate.path } or type_places.around(source, name)
  end
  local found = context.find(context, source, name)
  local declared = found.candidates[1]
  if declared and type_places.is_type(declared) then
    return { type = declared.name, path = declared.path, kind = declared.kind }
  elseif not declared and not context.gave_up then
    return { outside = found.outside or text }
  end
end

local function of_annotation(context, source, node, candidate)
  local owner = of_type_name(context, source, node, candidate)
  local element = nodes.element_type(source, node)
  if owner and element then
    owner.element = { source = source, node = element }
  end
  return owner
end

local function element_of(context, owner)
  local element = owner and owner.element
  return element and of_annotation(context, element.source, element.node, { container = "" }) or nil
end

local function of_elements(context, source, node)
  for _, owner in ipairs(M.of(context, source, node)) do
    if owner.element then
      return element_of(context, owner)
    end
  end
end

local function same_place(node, candidate)
  local row, column = node:start()
  return row == candidate.row and column == candidate.column
end

local function of_captured(context, source, captured, candidate)
  if captured.type then
    return of_annotation(context, source, captured.type, candidate)
  elseif captured.value then
    return M.of(context, source, captured.value)[1]
  elseif captured.element then
    return of_elements(context, source, captured.element)
  end
end

local function read_declaration(context, candidate)
  local source = not context.gave_up and candidate.row and context:source(candidate.path)
  if not source then
    return nil
  end
  local rows = { { candidate.row, candidate.row + 1 } }
  for _, captured in ipairs(sources.matches(source, "types", rows)) do
    local owner = captured.variable and same_place(captured.variable, candidate)
      and of_captured(context, source, captured, candidate)
    if owner then
      return owner
    end
  end
end

local function of_declaration(context, candidate)
  local key = table.concat({ candidate.path, candidate.row or "", candidate.column or "" }, "\0")
  if context.declared[key] == nil then
    context.declared[key] = read_declaration(context, candidate) or false
  end
  return context.declared[key] or nil
end

local function of_candidate(context, candidate)
  if candidate.kind == "file" then
    return { module = candidate.module, path = candidate.path }
  elseif type_places.is_type(candidate) then
    return { type = candidate.name, path = candidate.path, kind = candidate.kind }
  end
  return of_declaration(context, candidate)
end

local function proves(candidate, owner)
  return not owner.outside or candidate.tier <= rank.IMPORTED
end

local function of_candidates(context, source, candidates, name, is_indexed)
  local owners, assigned, text = {}, {}, sources.text_of(source, name)
  for _, candidate in ipairs(candidates[1] and rank.best(candidates) or {}) do
    local owner = of_candidate(context, candidate)
    owner = is_indexed and element_of(context, owner) or not is_indexed and owner or nil
    owners[#owners + 1] = owner and proves(candidate, owner) and owner or nil
    table.insert(assigned, { assigned_to = candidate.name, path = candidate.path })
  end
  if not is_indexed then
    table.insert(owners, { type = text, path = source.path, is_guess = true })
    vim.list_extend(owners, language_traits.of(source.language).members_are_assigned and assigned or {})
  end
  table.insert(owners, { hint = text })
  return owners
end

local function of_name(context, source, name, is_indexed)
  local text = sources.text_of(source, name)
  local found = context.find(context, source, name)
  local may_be_member = language_traits.of(source.language).members_need_no_receiver and not text:find("^%u")
  if found.outside or found.is_unknown_name and not may_be_member then
    return { { outside = found.outside or text } }
  end
  return of_candidates(context, source, found.candidates, name, is_indexed)
end

function M.of(context, source, node)
  if not context:may_go_deeper() then
    return {}
  end
  local module = expressions.module_named(context, source, node)
  local class = not module and expressions.instantiated_class(source, node)
  if module or class then
    return module and { module } or M.of(context, source, class)
  end
  local name, is_literal, is_indexed = expressions.deciding_name(source, node)
  if not name then
    return is_literal and { { outside = built_in } } or {}
  end
  local text = sources.text_of(source, name)
  if own_names[text] then
    local assigned = language_traits.of(source.language).members_are_assigned and { assigned_to = text, path = source.path } or nil
    return { type_places.around(source, name) or assigned, assigned }
  elseif text == "super" then
    return M.bases(context, type_places.around(source, name) or {}, source.language)
  end
  local package = expressions.package_named(context, source, node)
  if package then
    return vim.list_extend({ package }, package.is_guess and of_name(context, source, name, is_indexed) or {})
  end
  return of_name(context, source, name, is_indexed)
end

local function of_base(context, source, node)
  local name = expressions.deciding_name(source, node)
  local text = name and sources.text_of(source, name)
  if text and not context:definitions(text, source.language)[1] and not imports.of_name(source, text) then
    return { outside = text }
  end
  return of_annotation(context, source, node, { container = "" })
end

function M.bases(context, owner, language)
  local found, seen = {}, {}
  for _, place in ipairs(owner.type and type_places.of(context, owner, language) or {}) do
    local source = context:source(place.path)
    local rows = source and type_places.rows_naming_bases(source, owner, place) or {}
    for _, captured in ipairs(sources.matches(source, "types", rows)) do
      local base = captured.base
      if base and not seen[base:id()] and sources.text_of(source, captured.heir) == owner.type then
        seen[base:id()] = true
        found[#found + 1] = of_base(context, source, base)
      end
    end
  end
  return found
end

return M
