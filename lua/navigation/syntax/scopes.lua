local kinds = require("symbols.kinds")
local sources = require("navigation.syntax.source")

local M = {}

function M.plain_type(text)
  return (text:gsub("%b<>", ""):gsub("%b[]", ""):gsub("[%s*&\"'`]", ""):match("[%w_\128-\255]+$"))
end

local function definition_in(captured)
  for capture, node in pairs(captured) do
    local kind = capture:match("^definition%.(.+)")
    if kind then
      return kind, node
    end
  end
end

local function type_of(captured)
  if captured.scope then
    return captured.scope, captured["scope.name"]
  end
  local kind, node = definition_in(captured)
  if kind and captured.container then
    return node, captured.container
  elseif kind and kinds.is_type(kind) then
    return node, captured.name, kind
  end
end

function M.types_around(source, node)
  local row, column = node:start()
  local around = {}
  for _, captured in ipairs(sources.matches(source, "definitions", sources.row_of(node))) do
    local span, name, kind = type_of(captured)
    if span and vim.treesitter.is_in_node_range(span, row, column) and not name:equal(node) then
      table.insert(around, { span = span, name = name, kind = kind })
    end
  end
  table.sort(around, function(one, other)
    return one.span:byte_length() < other.span:byte_length()
  end)
  return around
end

function M.definition_at(source, node)
  for _, captured in ipairs(sources.matches(source, "definitions", sources.row_of(node))) do
    local kind, span = definition_in(captured)
    if kind and captured.name and captured.name:equal(node) then
      return { kind = kind, span = span, container = captured.container }
    end
  end
end

return M
