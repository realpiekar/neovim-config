local imports = require("navigation.syntax.imports")
local kinds = require("symbols.kinds")
local occurrences = require("occurrences")
local ownership = require("navigation.usages.ownership")
local scopes = require("navigation.syntax.scopes")
local sources = require("navigation.syntax.source")

local M = {}

local longest_text = 400
local callable_kinds = { ["function"] = true, method = true }

local function words_in(source, text)
  local pattern, found = "%f[%w_]" .. vim.pesc(text) .. "%f[^%w_]", {}
  for _, range in ipairs(sources.rows_with(source, text)) do
    for row = range[1], range[2] - 1 do
      local first, last = source.lines[row + 1]:find(pattern)
      while first do
        table.insert(found, { row = row, column = first - 1, end_column = last })
        first, last = source.lines[row + 1]:find(pattern, last + 1)
      end
    end
  end
  return found
end

local function names_by_row(source, text)
  local resolver = source.root and occurrences.in_rows(source, sources.rows_with(source, text))
  local rows = {}
  for name, symbol in pairs(resolver and resolver:symbols_spelled(text) or {}) do
    rows[name.row] = rows[name.row] or {}
    table.insert(rows[name.row], { name = name, symbol = symbol })
  end
  return rows
end

local function name_at(rows, place)
  return vim.iter(rows[place.row] or {}):find(function(known)
    return known.name.column <= place.column and place.column < known.name.end_column
  end)
end

local function is_prose(node)
  local type = node:type()
  return type:find("comment") ~= nil or type:find("string") ~= nil or type:find("text") ~= nil
end

local function is_target(source, place, targets)
  return vim.iter(targets):any(function(target)
    return target.path == source.path and target.row == place.row and target.column == place.column
  end)
end

local function declares_type_or_function(source, node)
  local declared = scopes.definition_at(source, node)
  return declared ~= nil and (kinds.is_type(declared.kind) or callable_kinds[declared.kind] ~= nil)
end

local function kind_of(source, node, place, known, targets)
  if is_target(source, place, targets) or declares_type_or_function(source, node) then
    return "definition"
  elseif imports.statement_around(node) then
    return "import"
  end
  return known and known.name.write and known.name.kind ~= "label" and "write" or "read"
end

local function add(found, source, place, kind, is_unsure)
  local last = found[#found]
  if last and last.row == place.row and last.kind == kind then
    return
  end
  local text = vim.trim(source.lines[place.row + 1]):sub(1, longest_text)
  table.insert(found, { kind = kind, row = place.row, column = place.column, text = text, is_unsure = is_unsure or nil })
end

function M.usages(source, target, owner_of)
  local found, known_names = {}, names_by_row(source, target.text)
  for _, place in ipairs(words_in(source, target.text)) do
    local node = source.root and source.root:named_descendant_for_range(place.row, place.column, place.row, place.end_column)
    local known = name_at(known_names, place)
    if not node or not known and is_prose(node) then
      add(found, source, place, is_target(source, place, target.targets) and "definition" or "text")
    else
      local owner = owner_of(source, node, known and known.symbol)
      if owner ~= ownership.FOREIGN then
        local is_unsure = owner == ownership.UNSURE and target.same_name > 1
        add(found, source, place, kind_of(source, node, place, known, target.targets), is_unsure)
      end
    end
  end
  return found
end

return M
