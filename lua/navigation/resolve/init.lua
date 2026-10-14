local by_text = require("navigation.resolve.by_text")
local contexts = require("navigation.resolve.context")
local imports = require("navigation.syntax.imports")
local language_traits = require("navigation.language_traits")
local names = require("navigation.resolve.names")
local rank = require("navigation.resolve.rank")
local sources = require("navigation.syntax.source")

local M = {}

function M.new_context(root, opts, patience_s)
  local context = contexts.new(root, opts, patience_s)
  context.find = names.find
  return context
end

function M.find(context, source, node)
  context.sources[source.path] = source
  context:start_search(node)
  return names.find(context, source, node)
end

function M.may_be_in_module(source, node)
  if imports.statement_around(node) then
    return true
  end
  local first = names.receiver_of(source, node)
  if not first or source.language == "go" and first:named_child_count() > 0 then
    return false
  elseif not language_traits.of(source.language).modules_are_imported then
    return true
  end
  while first:named_child_count() > 0 do
    first = first:named_child(0)
  end
  return imports.of_name(source, names.spelled(source, first)) ~= nil
end

function M.meaning_of_receiver(context, source, node)
  local receiver = names.receiver_of(source, node)
  if receiver and receiver:named_child_count() == 0 then
    context.sources[source.path] = source
    local text = names.spelled(source, receiver)
    local symbol, binding = context:symbol_at(source, text, receiver)
    return binding or symbol and symbol.reach == "local" and imports.at(source, text, symbol.definitions[1]) or symbol
  end
end

local function find_with_parsed_files(context, source, node)
  local found = M.find(context, source, node)
  return context.gave_up and M.find(context, source, node) or found
end

function M.definitions(root, source, node, opts)
  sources.compile_queries(source.language)
  local context = M.new_context(root, opts)
  local found = find_with_parsed_files(context, source, node)
  local candidates = found.candidates
  if context.gave_up and not candidates[1] then
    return by_text.definitions(root, source.path, names.spelled(source, node), source.language, opts)
  end
  return {
    name = names.spelled(source, node),
    best = candidates[1] and rank.best(candidates) or {},
    all = candidates,
    outside = found.outside,
    is_local = found.is_local or false,
    has_receiver = names.receiver_of(source, node) ~= nil,
  }
end

return M
