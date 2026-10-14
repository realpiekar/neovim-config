local kinds = require("symbols.kinds")
local M = {}

local assigned_kinds = { variable = true, constant = true, field = true }

local function by_position(a, b)
  if a.from ~= b.from then
    return a.from < b.from
  end
  return a.to > b.to
end

local function by_span_and_name(a, b)
  if a.span.from == b.span.from and a.span.to == b.span.to then
    return a.from < b.from
  end
  return by_position(a.span, b.span)
end

local function holds_definitions(kind)
  return kinds.is_type(kind) or kind == "module" or kind == "namespace"
end

local function with_defined_scopes(scopes, definitions)
  local all = vim.list_extend({}, scopes)
  for _, definition in ipairs(definitions) do
    if holds_definitions(definition.kind) then
      table.insert(all, definition.span)
    end
  end
  table.sort(all, by_position)
  return all
end

local function look_around(open, definition, keeps_local_functions)
  local is_kept = keeps_local_functions and definition.kind == "function"
  local names, inside_type, inside_object, passed_type, is_local = {}, false, false, not definition.member, false
  for index = #open, 1, -1 do
    local around = open[index]
    if around ~= definition.span and around.to >= definition.span.to then
      if around.name then
        inside_type = inside_type or #names == 0 and around.is_type and not is_local
        inside_object = inside_object or #names == 0 and around.is_object
        table.insert(names, 1, around.name)
        passed_type = passed_type or around.is_type
      elseif passed_type then
        if not is_kept then
          return
        end
        is_local = true
      end
    end
  end
  return table.concat(names, "."), inside_type, inside_object
end

local function move_inside(definition, container, inside_type)
  if definition.container then
    return
  elseif inside_type and definition.kind == "function" then
    definition.kind = "method"
  elseif inside_type and definition.kind == "variable" then
    definition.kind = "field"
  end
  definition.container = container
end

local function is_assigned_again(seen, definition, inside_object)
  if not assigned_kinds[definition.kind] then
    return false
  end
  local key = table.concat({ definition.container, definition.name, inside_object and "object" or "" }, "\0")
  local again = seen[key]
  seen[key] = true
  return again
end

local function open_scopes_before(position, open, waiting, next_index)
  while waiting[next_index] and waiting[next_index].from <= position do
    while open[1] and open[#open].to <= waiting[next_index].from do
      table.remove(open)
    end
    table.insert(open, waiting[next_index])
    next_index = next_index + 1
  end
  return next_index
end

function M.resolve(definitions, scopes, keeps_local_functions)
  table.sort(definitions, by_span_and_name)
  local waiting = with_defined_scopes(scopes, definitions)
  local open, next_index, seen, visible = {}, 1, {}, {}
  for _, definition in ipairs(definitions) do
    next_index = open_scopes_before(definition.span.from, open, waiting, next_index)
    local container, inside_type, inside_object = look_around(open, definition, keeps_local_functions)
    if container then
      move_inside(definition, container, inside_type)
      local is_loose_member = definition.container == "" and kinds.is_member(definition.kind)
      if not is_loose_member and not is_assigned_again(seen, definition, inside_object) then
        table.insert(visible, definition)
      end
    end
  end
  return visible
end

return M
