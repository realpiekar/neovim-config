local api = vim.api
local start_undo_step = require("replace.document.buffer").start_undo_step
local M = {}

local property_shorthands = {
  shorthand_property_identifier = true, shorthand_property_identifier_pattern = true,
  shorthand_field_identifier = true, shorthand_field_initializer = true,
}
local swift_functions = { function_declaration = true, init_declaration = true, protocol_function_declaration = true }
local swift_conditions = { if_statement = true, guard_statement = true, while_statement = true }

local function names_its_argument(node, parent)
  return parent:type() == "parameter" and #parent:field("external_name") == 0 and swift_functions[parent:parent():type()]
    and parent:field("name")[1]:equal(node)
end

local function unwraps_itself(node, parent)
  local following = node:next_sibling()
  return swift_conditions[parent:type()] and vim.list_contains(vim.tbl_map(function(bound)
    return bound:id()
  end, parent:field("bound_identifier")), node:id()) and not (following and following:type() == "=")
end

local function replacement_for(name, place, old, new)
  local node = name:node_at(place)
  local parent = node:parent()
  if property_shorthands[node:type()] or property_shorthands[parent:type()] then
    return old .. ": " .. new
  elseif name.language == "swift" and names_its_argument(node, parent) then
    return old .. " " .. new
  elseif name.language == "swift" and unwraps_itself(node, parent) then
    return new .. " = " .. old
  end
  return new
end

function M.edits(name, new)
  local edits = vim.tbl_map(function(place)
    local spelled = api.nvim_buf_get_text(name.buf, place.row, place.column, place.row, place.end_column, {})[1]
    local first, last = spelled:find(name.symbol.text, 1, true)
    first, last = first or 1, last or #spelled
    return {
      row = place.row, column = place.column + first - 1, end_column = place.column + last,
      text = replacement_for(name, place, spelled:sub(first, last), new),
    }
  end, name.symbol.places)
  table.sort(edits, function(one, other)
    return one.row < other.row or one.row == other.row and one.column < other.column
  end)
  return edits
end

function M.lines(buf, edits)
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  for index = #edits, 1, -1 do
    local edit = edits[index]
    local line = lines[edit.row + 1]
    lines[edit.row + 1] = line:sub(1, edit.column) .. edit.text .. line:sub(edit.end_column + 1)
  end
  return lines
end

function M.write(buf, edits)
  start_undo_step(buf)
  for index = #edits, 1, -1 do
    local edit = edits[index]
    api.nvim_buf_set_text(buf, edit.row, edit.column, edit.row, edit.end_column, { edit.text })
  end
end

return M
