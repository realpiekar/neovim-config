local extract = require("symbols.build.extract")
local helpers = require("helpers")

local M = {}

vim.opt.rtp:append(vim.fn.stdpath("data") .. "/site")

local function unindent(text)
  return vim.text.indent(0, (text:gsub("%s+$", "")))
end

local function describe(definition)
  local container = definition.container == "" and "" or definition.container .. "."
  return ("%s %s%s"):format(definition.kind, container, definition.name)
end

function M.find(language, source)
  assert(vim.treesitter.language.add(language), "the parser is not installed: " .. language)
  return extract.definitions(unindent(source) .. "\n", language)
end

function M.check(language, source, expected)
  helpers.equal(vim.split(unindent(expected), "\n"), vim.tbl_map(describe, M.find(language, source)))
end

return M
