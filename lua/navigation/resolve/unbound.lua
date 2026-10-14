local disk = require("symbols.store.disk")
local imports = require("navigation.syntax.imports")
local kinds = require("symbols.kinds")
local language_traits = require("navigation.language_traits")
local members = require("navigation.resolve.members")
local module_names = require("navigation.resolve.module_names")
local paths = require("navigation.modules.paths")
local rank = require("navigation.resolve.rank")
local scopes = require("navigation.syntax.scopes")
local sources = require("navigation.syntax.source")

local M = {}

local function same_package(_, source, definition)
  return paths.parent(definition.path) == paths.parent(source.path)
end

local function is_global_in_ecma(_, source, definition)
  return definition.path:find("%.d%.ts$") ~= nil or not imports.of_file(source)[1]
end

local function is_global_in_lua(context, _, definition)
  local text = disk.read(context.root .. "/" .. definition.path) or ""
  local line = vim.split(text, "\n", { plain = true })[definition.row + 1] or ""
  return definition.container == "" and not line:find("^%s*local%s")
end

local function is_macro(_, _, definition)
  return definition.kind == "macro"
end

local function never()
  return false
end

local function always()
  return true
end

local seen_without_import = {
  go = same_package, javascript = is_global_in_ecma, lua = is_global_in_lua, python = never, rust = is_macro,
  scala = always, swift = always, tsx = is_global_in_ecma, typescript = is_global_in_ecma,
}

local function in_types_around(context, source, node, text)
  local owners = {}
  for _, around in ipairs(language_traits.of(source.language).members_need_no_receiver and scopes.types_around(source, node) or {}) do
    table.insert(owners, {
      type = scopes.plain_type(sources.text_of(source, around.name)), path = source.path, kind = around.kind,
    })
  end
  return (members.find_certain(context, source, text, owners))
end

local function through_stars(context, source, _, text)
  for _, binding in ipairs(context:imports(source)) do
    if binding.wildcard then
      local found = module_names.find(context, source, binding.located, text)
      local type = language_traits.of(source.language).members_need_no_receiver and binding.module:match("([%w_]+)$")
      found = not found[1] and type and members.find_certain(context, source, text, { { type = type, kind = "object" } }) or found
      if found[1] then
        return found
      end
    end
  end
  return {}
end

local function seen_from_here(context, source, node, text)
  local is_visible = seen_without_import[source.language] or always
  local is_nested_hidden = language_traits.of(source.language).members_need_no_receiver
  local candidates = vim.tbl_filter(function(definition)
    local is_hidden = is_nested_hidden and definition.container ~= "" or kinds.needs_owner(definition.kind)
    local is_in_this_file = definition.path == source.path and definition.container == ""
    return not is_hidden and (is_in_this_file or is_visible(context, source, definition))
  end, context:definitions(text, source.language))
  local types = node:type() == "type_identifier" and vim.tbl_filter(function(definition)
    return kinds.is_type(definition.kind)
  end, candidates) or {}
  return rank.order(source.path, rank.with_tier(types[1] and types or candidates, function(definition)
    return rank.tier_by_place(source, definition)
  end))
end

local function crate(context, source, _, text)
  local located = source.language == "rust" and context:locate(source, text)
  return located and { module_names.file_candidate(context, located) } or {}
end

function M.find(context, source, node, text)
  for _, look in ipairs({ in_types_around, through_stars, seen_from_here, crate }) do
    local found = look(context, source, node, text)
    if found[1] then
      return { candidates = found }
    end
  end
  return { candidates = {}, is_unknown_name = true }
end

return M
