local folders = require("navigation.modules.folders")
local imports = require("navigation.syntax.imports")
local language_traits = require("navigation.language_traits")
local modules = require("navigation.modules")
local occurrences = require("occurrences")
local sources = require("navigation.syntax.source")
local symbols = require("symbols")

local M = {}

local longest_search_s, most_steps, most_nearby_rows, most_read_rows = 0.035, 40, 150, 20000

local Context = {}
Context.__index = Context

function M.new(root, opts, patience_s)
  local context = setmetatable({
    root = root,
    folders = folders.new(root),
    index_opts = vim.tbl_extend("error", { root = root }, opts or {}),
    patience_s = patience_s or longest_search_s,
    located = {},
    named = {},
    gave_up = true,
  }, Context)
  context:forget_sources()
  context:start_search()
  return context
end

function Context:forget_sources()
  self.sources, self.occurrences_read, self.found, self.declared = {}, {}, {}, {}
end

function Context:start_search(asked)
  if self.gave_up then
    self.found, self.declared = {}, {}
  end
  self.gave_up, self.steps, self.started_s, self.asked = false, 0, os.clock(), asked
end

function Context:may_go_deeper()
  self.steps = self.steps + 1
  self.gave_up = self.gave_up or self.steps > most_steps or os.clock() - self.started_s > self.patience_s
  return not self.gave_up
end

function Context:locate(source, module)
  local key = source.path .. "\0" .. module
  self.located[key] = self.located[key] or modules.locate(self.folders, source, module)
  return self.located[key]
end

function Context:imports(source)
  return vim.tbl_map(function(binding)
    return vim.tbl_extend("error", binding, { located = self:locate(source, binding.module) })
  end, imports.of_file(source))
end

function Context:source(path)
  if self.sources[path] == nil then
    self.sources[path] = sources.of_file(self.root, path) or false
  end
  return self.sources[path] or nil
end

function Context:definitions(name, language)
  self.named[name] = self.named[name] or symbols.find(name, self.index_opts)
  return vim.tbl_filter(function(definition)
    return language_traits.are_related(language, definition.language)
  end, self.named[name])
end

local function rows_of(node)
  local first, _, last = node:range()
  return first, last + 1
end

local function enclosing(node, most_rows)
  while node:parent() and node:parent():parent() do
    local first, last = rows_of(node:parent())
    if last - first > most_rows then
      return node
    end
    node = node:parent()
  end
  return node
end

local function rows_within(ranges, first, last)
  return vim.tbl_filter(function(range)
    return range[1] < last and range[2] > first
  end, ranges)
end

local function count_rows(ranges)
  return vim.iter(ranges):fold(0, function(count, range)
    return count + range[2] - range[1]
  end)
end

function Context:occurrences(source, text, first, last)
  local key = table.concat({ source.path, text, first or "", last or "" }, "\0")
  if self.occurrences_read[key] == nil then
    local ranges = sources.rows_with(source, text)
    local inside = first and rows_within(ranges, first, last) or ranges
    local is_whole_file = first and #inside == #ranges
    if is_whole_file then
      self.occurrences_read[key] = self:occurrences(source, text) or false
    else
      self.occurrences_read[key] = count_rows(inside) <= most_read_rows and occurrences.in_rows(source, inside) or false
    end
  end
  return self.occurrences_read[key] or nil
end

function Context:symbol_at(source, text, node)
  local row, column = node:start()
  local symbol
  for _, most_rows in ipairs({ most_nearby_rows, math.huge }) do
    local nearby = self:occurrences(source, text, rows_of(enclosing(node, most_rows)))
    symbol = nearby and nearby:symbol_at(row, column)
    local reach = symbol and symbol.definitions[1] and symbol.reach
    if reach == "local" or reach == "member" and most_rows == math.huge then
      return symbol
    end
  end
  local binding = imports.of_name(source, text)
  if binding then
    return symbol, binding
  end
  local everywhere = self:occurrences(source, text)
  return everywhere and everywhere:symbol_at(row, column)
end

return M
