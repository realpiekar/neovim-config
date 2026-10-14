local regions = require("occurrences.regions")
local word_set = require("occurrences.word_set")

local M = {}

local ecma = { reserved = word_set("Infinity NaN constructor") }
local languages = {
  bash = { reserved = word_set("do done elif else esac fi then") },
  javascript = ecma,
  rust = { reserved = word_set("Self dyn else extern in move ref static") },
  scala = { reserved = word_set("super this") },
  sql = { reserved = {}, ignores_case = true },
  swift = { reserved = word_set("Self defer init self"), wraps_properties = true },
  tsx = ecma,
  typescript = ecma,
}
local other_language = { reserved = {} }
local backtick, quote, dollar = ("`\"$"):byte(1, 3)

local function add_region(file, kind, node, metadata)
  local _, _, start, _, _, finish = node:range(true)
  local place = ("%s %d %d"):format(kind, start, finish)
  if file.known_regions[place] then
    return
  end
  file.known_regions[place] = true
  local region = { kind = kind, start = start, finish = finish }
  table.insert(file.regions, region)
  for name in (metadata.implicit or ""):gmatch("%S+") do
    file.implicit[name] = file.implicit[name] or {}
    table.insert(file.implicit[name], region)
  end
end

local function spelling(file, text)
  local first = text:byte()
  if first == backtick or first == quote then
    text = text:sub(2, -2)
  elseif first == dollar and file.language.wraps_properties then
    text = text:gsub("^%$(%a)", "%1")
  end
  return file.language.ignores_case and text:lower() or text
end

local function is_name(file, text)
  return text:find("^%D") and text:find("[%w\128-\255]") and not file.language.reserved[text]
end

local function insert_name(file, kind, row, column, start, text)
  local name = { kind = kind, row = row, column = column, end_column = column + #text, start = start, write = false }
  text = spelling(file, text)
  if not is_name(file, text) then
    return
  end
  name.text = text
  file.at[start] = name
  file.spelled[text] = file.spelled[text] or {}
  table.insert(file.spelled[text], name)
  file.rows[row] = file.rows[row] or {}
  table.insert(file.rows[row], name)
end

local function is_outside(row, row_range)
  return row_range ~= nil and (row < row_range[1] or row >= row_range[2])
end

local function add_name(file, kind, node)
  local row, column, start, end_row, end_column = node:range(true)
  local name = file.at[start]
  if name and not is_outside(row, file.row_range) then
    name.kind, name.write = kind, false
  elseif not name and row == end_row then
    insert_name(file, kind, row, column, start, file.lines[row + 1]:sub(column + 1, end_column))
    name = file.at[start]
  end
  if name and vim.startswith(kind, "definition") then
    file.last_definition = name
  end
end

local function add_path(file, kind, node)
  local row, column, start, end_row, end_column = node:range(true)
  if row ~= end_row or is_outside(row, file.row_range) then
    return
  end
  for offset, segment in file.lines[row + 1]:sub(column + 1, end_column):gmatch("()([^.%s]+)") do
    insert_name(file, kind, row, column + offset - 1, start + offset - 1, segment)
  end
end

local function add_write(file, _, node)
  local row, _, start = node:start()
  if file.at[start] and not is_outside(row, file.row_range) then
    file.at[start].write = true
  end
end

local function add_value(file, _, node)
  local _, _, finish = node:end_()
  if file.last_definition then
    file.last_definition.visible_from = finish
  end
end

local function add_type(file, kind, node)
  local _, _, start = node:start()
  table.insert(file.types, { kind = kind, start = start })
end

local special = {
  ["declaration.value"] = add_value,
  ["type.base"] = add_type,
  ["type.name"] = add_type,
  path = add_path,
  write = add_write,
}

local function reader_of(capture)
  if vim.startswith(capture, "_") then
    return nil
  end
  return special[capture] or (regions.is_region(capture) and add_region) or add_name
end

local function read_captures(file, source, query, row_range)
  local readers = vim.tbl_map(reader_of, query.captures)
  local first, last = unpack(row_range or { 0, -1 })
  file.row_range = row_range
  for id, node, metadata in query:iter_captures(source.root, source.text, first, last) do
    local read = readers[id]
    if read then
      read(file, query.captures[id], node, metadata)
    end
  end
end

function M.read(source, query, row_ranges)
  local file = {
    language = languages[source.language] or other_language,
    lines = source.lines,
    at = {},
    implicit = {},
    known_regions = {},
    regions = {},
    rows = {},
    spelled = {},
    types = {},
  }
  if row_ranges then
    for _, row_range in ipairs(row_ranges) do
      read_captures(file, source, query, row_range)
    end
  else
    read_captures(file, source, query)
  end
  file.lines = nil
  return file
end

return M
