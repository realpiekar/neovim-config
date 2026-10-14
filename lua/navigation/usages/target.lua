local occurrences = require("occurrences")
local symbols = require("symbols")

local api = vim.api
local M = {}

local function is_indexed(place, definitions)
  return vim.iter(definitions):any(function(definition)
    return definition.path == place.path and definition.row == place.row
  end)
end

local function label_of(found, targets)
  local owner = targets[1] and not targets[2] and targets[1].kind ~= "variable" and targets[1].container or ""
  return owner ~= "" and owner .. "." .. found.name or found.name
end

local function distinct(definitions)
  local seen = {}
  return vim.tbl_filter(function(definition)
    local key = definition.path .. "\0" .. definition.container
    local is_new = not seen[key]
    seen[key] = true
    return is_new
  end, definitions)
end

function M.of(origin, found)
  local definitions = symbols.find(found.name, { root = origin.root })
  local first = found.best[1]
  local is_found_by_syntax = origin.node and origin.language and first and first.is_here and first.kind ~= "file"
  local is_only_here = is_found_by_syntax and not is_indexed(first, definitions)
  local is_local = found.is_local or is_only_here
  local targets = vim.tbl_map(function(place)
    return { path = place.path, name = place.name, container = place.container, row = place.row, column = place.column, kind = place.kind }
  end, found.best)
  return {
    root = origin.root, text = found.name, label = label_of(found, targets), targets = targets, is_local = is_local or false,
    is_indexed = symbols.status(origin.root).complete or false, is_out_of_reach = found.out_of_reach ~= nil, same_name = is_local and 1 or #distinct(definitions),
  }
end

function M.local_usages(origin, target)
  local place = target.targets[1]
  local found = occurrences.find(origin.buf, place.row, place.column) or {}
  local usages = {}
  for _, other in ipairs(found) do
    local is_definition = other.row == place.row and other.column == place.column
    local kind = is_definition and "definition" or other.write and "write" or "read"
    local text = vim.trim(api.nvim_buf_get_lines(origin.buf, other.row, other.row + 1, false)[1])
    local last = usages[#usages]
    if not last or last.row ~= other.row or last.kind ~= kind then
      table.insert(usages, { kind = kind, row = other.row, column = other.column, text = text })
    end
  end
  return { { path = origin.path, usages = usages } }
end

return M
