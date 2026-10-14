local by_text = require("navigation.resolve.by_text")
local origins = require("navigation.origin")
local resolve = require("navigation.resolve")
local symbols = require("symbols")

local M = {}

local longest_owner = 60

function M.of(origin)
  local found = origin.node and resolve.definitions(origin.root, origin.source, origin.node)
  if found and (found.best[1] or found.outside) then
    return found
  end
  local by_name = by_text.definitions(origin.root, origin.path, origin.word, origin.language)
  if found and origin.language then
    found.out_of_reach = not found.has_receiver and by_text.top_level(by_name) or nil
    return found
  elseif by_name.best[1] or origin.source and origin.language then
    return by_name
  end
  return by_text.declared_in_lines(vim.api.nvim_buf_get_lines(origin.buf, 0, -1, false), origin.path, origin.word)
end

function M.at_cursor()
  local origin = origins.at_cursor()
  if origin then
    return origin, M.of(origin)
  end
end

function M.is_at(origin, place)
  return place.is_here and place.row == origin.row and place.column <= origin.column and origin.column < place.end_column
end

function M.explain_absence(origin, found)
  local status = symbols.status(origin.root)
  if status.indexing and not status.complete then
    return ("No definition of %s yet, the project is still being indexed"):format(found.name)
  elseif found.outside and found.outside ~= found.name then
    local owner = vim.split(found.outside, "\n")[1]:sub(1, longest_owner)
    return ("%s comes from %s, outside this project"):format(found.name, owner)
  elseif found.out_of_reach then
    return ("%s is defined in %s, but not imported here"):format(found.name, found.out_of_reach.path)
  end
  return ("No definition of %s in this project"):format(found.name)
end

return M
