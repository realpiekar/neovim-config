local candidates = require("navigation.resolve.candidates")
local members = require("navigation.resolve.members")
local nodes = require("navigation.resolve.nodes")
local rank = require("navigation.resolve.rank")

local M = {}

local longest_signature = 60

local function called_around(source, node)
  while node and not nodes.is_call(node) and not node:type():find("^jsx_.*element$") do
    node = node:parent()
  end
  local called = node and (node:field("name")[1] or nodes.inner(source, node))
  return called and nodes.name_in(called)
end

local function mentioned_in_signature(callee, defined, text)
  for row = callee.row, callee.row + longest_signature do
    local first, last = (defined.lines[row + 1] or ""):find("%f[%w_]" .. vim.pesc(text) .. "%f[^%w_]")
    if first and not (row == callee.row and first - 1 == callee.column) then
      return candidates.at(callee.path, row, first - 1, last, {
        kind = "variable", name = text, container = callee.name, tier = rank.PROVEN,
      })
    end
  end
end

function M.find(context, source, node, text)
  local called = called_around(source, node:parent())
  local callee = called and not called:equal(node) and context.find(context, source, called).candidates[1]
  local defined = callee and context:source(callee.path)
  if not defined then
    return { candidates = {} }
  end
  local fields = members.find_certain(context, defined, text, { { type = callee.name, path = callee.path } })
  return { candidates = fields[1] and fields or { mentioned_in_signature(callee, defined, text) } }
end

return M
