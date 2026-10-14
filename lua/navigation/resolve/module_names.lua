local candidates = require("navigation.resolve.candidates")
local disk = require("symbols.store.disk")
local imports = require("navigation.syntax.imports")
local kinds = require("symbols.kinds")
local language_traits = require("navigation.language_traits")
local modules = require("navigation.modules")
local rank = require("navigation.resolve.rank")
local sources = require("navigation.syntax.source")

local M = {}

local tiers = { [modules.SAME] = rank.PROVEN, [modules.INSIDE] = rank.LIKELY, [modules.SIMILAR] = rank.LIKELY + 0.5 }
local own_names = { self = true, this = true }

function M.file_candidate(context, located)
  local file = modules.main_file(context.root, located)
  if file then
    local name = located.segments[#located.segments] or located.module
    return candidates.at(file, 0, 0, 0, { kind = "file", name = name, tier = rank.PROVEN, module = located })
  end
end

local function has_submodules(source)
  return language_traits.of(source.language).has_submodules
end

local function is_exported(source, located, definition)
  local owner = rank.owner_name(definition)
  local needs_path = has_submodules(source) and owner ~= "" and owner ~= located.segments[#located.segments]
  return not needs_path and not kinds.needs_owner(definition.kind)
end

local function defined_in(context, source, located, text)
  local found = {}
  for _, definition in ipairs(context:definitions(text, source.language)) do
    local closeness = is_exported(source, located, definition) and modules.closeness(located, definition.path)
    if closeness then
      table.insert(found, vim.tbl_extend("force", definition, { tier = tiers[closeness] }))
    end
  end
  return rank.order(source.path, found)
end

local function declared_package(context, path)
  local names = {}
  for line in (disk.read(context.root .. "/" .. path) or ""):gmatch("[^\r\n]+") do
    table.insert(names, line:match("^package%s+([%w_.]+)%s*[;{:]?%s*$"))
  end
  return table.concat(names, ".")
end

local function in_declared_package(context, source, located, text)
  if not language_traits.of(source.language).packages_precede_names then
    return {}
  end
  local found = vim.tbl_filter(function(definition)
    return definition.container == ""
      and vim.endswith("." .. declared_package(context, definition.path), "." .. located.module)
  end, context:definitions(text, source.language))
  return rank.order(source.path, rank.with_tier(found, rank.PROVEN))
end

local function through_stars(context, source, text)
  local bindings = vim.tbl_filter(function(binding)
    return binding.wildcard and binding.located.file ~= source.path
  end, context:imports(source))
  for _, look in ipairs({ defined_in, M.find }) do
    for _, binding in ipairs(bindings) do
      local found = look(context, source, binding.located, text)
      if found[1] then
        return found
      end
    end
  end
  return {}
end

local function exported_again(context, located, text)
  local source = located.file and context:may_go_deeper() and context:source(located.file)
  if not source then
    return {}
  end
  local binding = imports.of_name(source, text)
  if binding then
    return M.of_binding(context, source, binding).candidates
  end
  return through_stars(context, source, text)
end

local function submodule(context, source, located, text)
  if not has_submodules(source) then
    return nil
  end
  local separator = located.module:find("%.$") and "" or "."
  local inner = context:locate(source, located.module .. separator .. text)
  if inner.file and inner.file ~= located.file then
    return M.file_candidate(context, inner)
  end
end

local function is_prose(source, row, column)
  local type = source.root:descendant_for_range(row, column, row, column):type()
  return type:find("comment") ~= nil or type:find("string") ~= nil
end

local function first_match(line, patterns)
  for _, pattern in ipairs(patterns) do
    local first, last = line:match(pattern)
    if first then
      return first, last
    end
  end
end

local function first_mention(context, path, patterns, text)
  local source = path and context:source(path)
  for index, line in ipairs(source and source.lines or {}) do
    local first, last = first_match(line, patterns)
    if first and not is_prose(source, index - 1, first - 1) then
      return candidates.at(path, index - 1, first - 1, last - 1, { name = text, tier = rank.LIKELY })
    end
  end
end

function M.assignment(context, owner, text)
  local assigned = "()" .. vim.pesc(text) .. "()%s*=%f[^=]"
  local patterns = { "%f[%w_]" .. vim.pesc(owner.assigned_to) .. "%." .. assigned }
  if own_names[owner.assigned_to] then
    vim.list_extend(patterns, { "[{,]%s*" .. assigned, "^%s*" .. assigned })
  end
  return first_mention(context, owner.path, patterns, text)
end

function M.find(context, source, located, text)
  local found = defined_in(context, source, located, text)
  if found[1] and (found[1].tier == rank.PROVEN or #rank.best(found) == 1 and not has_submodules(source)) then
    return found
  end
  local again = exported_again(context, located, text)
  if again[1] then
    return again
  end
  local inner = submodule(context, source, located, text)
  if inner or found[1] then
    return inner and { inner } or found
  end
  local declared = in_declared_package(context, source, located, text)
  if declared[1] then
    return declared
  end
  return { first_mention(context, located.file, { "%f[%w_]()" .. vim.pesc(text) .. "()%f[^%w_]" }, text) }
end

local function default_export(context, source, located, alias)
  local mention = first_mention(context, located.file, { "()export default()" }, alias)
  if not mention then
    return M.find(context, source, located, alias)
  end
  local line = context:source(located.file).lines[mention.row + 1]
  local name = line:match("export default ([%w_$]+);?%s*$") or alias
  local found = defined_in(context, source, located, name)
  return found[1] and found[1].path == located.file and found or { mention }
end

function M.of_binding(context, source, binding)
  local located = context:locate(source, binding.module)
  local found
  if binding.default then
    found = default_export(context, source, located, binding.alias)
  elseif binding.name then
    found = M.find(context, source, located, binding.name)
  else
    found = { M.file_candidate(context, located) }
  end
  local outside = not found[1] and binding.module ~= "" and binding.module or nil
  return { candidates = found, outside = outside, module = not binding.name and located or nil }
end

function M.text_before(source, node, module)
  local name = vim.pesc(sources.text_of(source, node))
  return module:match("^(.-%f[%w_]" .. name .. ")%f[^%w_]")
end

return M
