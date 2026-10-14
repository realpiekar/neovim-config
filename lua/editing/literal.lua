local api, fn = vim.api, vim.fn
local M = {}

local code_inside_string = { interpolation = true, interpolated_expression = true }
local irregular_kinds = {
  literal = "string", rune_literal = "string", concatenated_string = "code", unquoted_string = "code",
}

local function kind_of(node)
  local name = node:type()
  if irregular_kinds[name] then
    return irregular_kinds[name]
  elseif name:find("comment", 1, true) then
    return "comment"
  end
  return (name:find("string", 1, true) or name:find("^char.*literal$")) and "string" or "code"
end

local function current_parser()
  local buf = api.nvim_get_current_buf()
  return vim.treesitter.highlighter.active[buf] and vim.treesitter.get_parser(buf, nil, { error = false }) or nil
end

local function holds_code(node)
  return code_inside_string[node:type()] or node:type():find("substitution$") ~= nil
end

local function outermost_literal(node)
  local found, kind
  while node and not holds_code(node) do
    local current = kind_of(node)
    if current ~= "code" then
      found, kind = node, current
    end
    node = node:parent()
  end
  return found, kind, node and node:parent()
end

local function node_at(parser, row, col)
  return parser:named_node_for_range({ row, col, row, col + 1 })
end

local function syntax_kind(row, col)
  local name = fn.synIDattr(fn.synIDtrans(fn.synID(row + 1, col + 1, 1)), "name")
  if name == "String" or name == "Character" then
    return "string"
  end
  return name == "Comment" and "comment" or nil
end

function M.has_parser()
  return current_parser() ~= nil
end

function M.at(row, col)
  local parser = current_parser()
  if not parser then
    local kind = vim.bo.syntax ~= "" and syntax_kind(row, col) or nil
    return kind and { id = kind, kind = kind }
  end
  local node, kind = outermost_literal(node_at(parser, row, col))
  return node and { id = node:id(), kind = kind, last_row = node:end_() }
end

function M.strings_around(row, col)
  local parser, strings = current_parser(), {}
  local node = parser and node_at(parser, row, col)
  while node do
    local found, kind, above = outermost_literal(node)
    if kind == "string" then
      table.insert(strings, found)
    end
    node = above
  end
  return strings
end

function M.is_between_its_characters(row, col)
  local before = col > 0 and M.at(row, col - 1)
  if not before then
    return false
  elseif col < #fn.getline(row + 1) then
    local after = M.at(row, col)
    return after ~= nil and after.id == before.id
  end
  return before.kind == "comment" or before.last_row ~= nil and before.last_row > row
end

return M
