local M = {}

local Leaves = {}
Leaves.__index = Leaves

local function rules_out_name(capture)
  local kind = capture:match("^[^.]+")
  return kind == "keyword" or kind == "comment" or kind == "string" or kind == "number" or kind == "boolean"
end

local function nodes_ruled_out(buf, root, language)
  local ruled_out = {}
  local query = vim.treesitter.query.get(language, "highlights")
  if query then
    for id, node in query:iter_captures(root, buf) do
      local key = node:id()
      ruled_out[key] = ruled_out[key] or rules_out_name(query.captures[id])
    end
  end
  return ruled_out
end

function M.read(buf, root, language)
  return setmetatable({ buf = buf, root = root, language = language }, Leaves)
end

function Leaves:is_name(node)
  self.ruled_out = self.ruled_out or nodes_ruled_out(self.buf, self.root, self.language)
  local holder = node
  while holder and self.ruled_out[holder:id()] == nil do
    holder = holder:parent()
  end
  return not (holder and self.ruled_out[holder:id()])
end

function Leaves:text_of(node)
  local row, _, end_row = node:range()
  local text = node:named() and node:child_count() == 0 and row == end_row and vim.treesitter.get_node_text(node, self.buf)
  return text and text ~= "" and not text:find("%s") and text or nil
end

function Leaves:find(row, column)
  local wanted = self.root:named_descendant_for_range(row, column, row, column + 1)
  local text = wanted and self:text_of(wanted)
  if not text or not self:is_name(wanted) then
    return {}
  end
  local places = {}
  local query = vim.treesitter.query.parse(self.language, ("(%s) @leaf"):format(wanted:type()))
  for _, node in query:iter_captures(self.root, self.buf) do
    if self:text_of(node) == text and self:is_name(node) then
      local start_row, start_column, _, end_column = node:range()
      table.insert(places, { row = start_row, column = start_column, end_column = end_column, write = false })
    end
  end
  return places
end

return M
