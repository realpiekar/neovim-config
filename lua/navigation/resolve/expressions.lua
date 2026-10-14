local imports = require("navigation.syntax.imports")
local language_traits = require("navigation.language_traits")
local nodes = require("navigation.resolve.nodes")
local sources = require("navigation.syntax.source")

local M = {}

local empty_values = { None = true, ["nil"] = true, null = true, undefined = true }

local function is_name(source, node)
  local text = sources.text_of(source, node)
  return node:named_child_count() == 0 and not empty_values[text] and text:find("^[%w_$@`\128-\255]") ~= nil
end

function M.deciding_name(source, node)
  local is_indexed = false
  while not nodes.is_literal(node) do
    is_indexed = is_indexed or nodes.is_indexing(node)
    local inner = nodes.inner(source, node)
    if not inner or inner:equal(node) then
      return is_name(source, node) and node or nil, false, is_indexed
    end
    node = inner
  end
  return nil, true, is_indexed
end

function M.written_in_quotes(source, node)
  local text = sources.text_of(source, node):match("^[\"']([%w_.]+)[\"']$")
  return text and { type = text:match("[^.]+$") } or nil
end

function M.module_named(context, source, node)
  local called = nodes.is_call(node) and nodes.inner(source, node)
  if not called or sources.text_of(source, called) ~= "require" then
    return nil
  end
  local module = sources.text_of(source, node):match("^require%s*%(?%s*[\"']([^\"']+)[\"']%s*%)?$")
  return module and { module = context:locate(source, module), path = source.path }
end

local function first_name(node)
  while node:named_child(0) do
    node = node:named_child(0)
  end
  return node
end

function M.package_named(context, source, node)
  local path = sources.text_of(source, node)
  local is_path = path:find("^%l[%w_.]*$") and not path:find("%.%u")
  if not is_path or not language_traits.of(source.language).packages_precede_names then
    return nil
  end
  local first = first_name(node)
  local first_text = sources.text_of(source, first)
  if context.find(context, source, first).candidates[1] or context.gave_up then
    return nil
  end
  local binding = imports.of_name(source, first_text)
  if binding and binding.name and binding.module ~= "" then
    path = binding.module .. "." .. binding.name .. path:sub(#first_text + 1)
  end
  return { module = context:locate(source, path), path = source.path, is_guess = not binding }
end

function M.instantiated_class(source, node)
  local called = source.language == "lua" and nodes.is_call(node) and node:field("name")[1]
  local class = called and called:field("table")[1]
  if class and sources.text_of(source, called):find("[.:]new$") then
    return class
  elseif called and sources.text_of(source, called) == "setmetatable" then
    local arguments = node:field("arguments")[1]
    return arguments and arguments:named_child(1)
  end
end

return M
