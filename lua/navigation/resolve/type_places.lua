local kinds = require("symbols.kinds")
local language_traits = require("navigation.language_traits")
local scopes = require("navigation.syntax.scopes")
local sources = require("navigation.syntax.source")

local M = {}

function M.is_type(candidate)
  return kinds.is_type(candidate.kind) or candidate.kind == "namespace"
end

function M.around(source, node)
  local around = scopes.types_around(source, node)[1]
  local name = around and scopes.plain_type(sources.text_of(source, around.name))
  return name and { type = name, path = source.path, kind = around.kind } or nil
end

function M.of(context, owner, language)
  return vim.tbl_filter(function(definition)
    local may_be_elsewhere = not owner.path or language_traits.of(language).types_are_extended_elsewhere
    return M.is_type(definition) and (may_be_elsewhere or definition.path == owner.path)
  end, context:definitions(owner.type, language))
end

function M.rows_naming_bases(source, owner, place)
  local are_elsewhere = language_traits.of(source.language).types_are_extended_elsewhere
  return are_elsewhere and sources.rows_with(source, owner.type) or { { place.row, place.row + 1 } }
end

return M
