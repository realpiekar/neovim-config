local companions = require("navigation.resolve.companions")
local kinds = require("symbols.kinds")
local language_traits = require("navigation.language_traits")
local module_names = require("navigation.resolve.module_names")
local modules = require("navigation.modules")
local owners = require("navigation.resolve.owners")
local rank = require("navigation.resolve.rank")

local M = {}

local shortest_hint = 3

local function declared_in(context, source, owner, text)
  local declared = vim.tbl_filter(function(definition)
    return rank.owner_name(definition) == owner.type
  end, context:definitions(text, source.language))
  local traits = language_traits.of(source.language)
  if owner.path then
    local folder = vim.fs.dirname(owner.path)
    local near = vim.tbl_filter(function(definition)
      return definition.path == owner.path or traits.types_span_their_folder and vim.fs.dirname(definition.path) == folder
    end, declared)
    declared = (near[1] or owner.is_guess or not traits.types_are_extended_elsewhere) and near or declared
  end
  return rank.with_tier(companions.members_declared_in(context, declared, owner.kind), rank.PROVEN)
end

local function embedded(context, source, base, text)
  return rank.with_tier(vim.tbl_filter(function(definition)
    return kinds.is_type(definition.kind) and definition.path == base.path
  end, base.type == text and context:definitions(text, source.language) or {}), rank.PROVEN)
end

local function in_type(context, source, owner, text, seen)
  local key = table.concat({ owner.type, owner.path or "", owner.kind == "object" and "object" or "" }, "\0")
  if seen[key] then
    return {}
  end
  seen[key] = true
  local found = declared_in(context, source, owner, text)
  if found[1] or owner.is_guess or not context:may_go_deeper() then
    return found
  end
  local outside
  for _, base in ipairs(owners.bases(context, owner, source.language)) do
    if base.type then
      local inherited, further_outside = embedded(context, source, base, text), nil
      if not inherited[1] then
        inherited, further_outside = in_type(context, source, base, text, seen)
      end
      if inherited[1] then
        return inherited
      end
      outside = outside or further_outside
    end
    outside = outside or base.outside
  end
  return {}, outside
end

local function last_word(name)
  return (name:match("%u%l+%d*$") or name:match("[^_]+$") or name):lower()
end

local function resembles(owner_name, hint)
  if owner_name == "" or #hint < shortest_hint then
    return nil
  elseif owner_name:lower():gsub("_", "") == hint:lower():gsub("_", "") then
    return rank.LIKELY
  elseif last_word(owner_name) == last_word(hint) then
    return rank.LIKELY + 0.5
  end
end

local function mark_imported(context, source, candidates)
  local bindings = context:imports(source)
  for _, candidate in ipairs(candidates) do
    local is_imported = candidate.tier > rank.IMPORTED and vim.iter(bindings):any(function(binding)
      return modules.closeness(binding.located, candidate.path) ~= nil
    end)
    candidate.tier = is_imported and rank.IMPORTED or candidate.tier
  end
end

local function may_be_meant(source, definition, is_called)
  local fits = source.language ~= "rust" or (definition.kind ~= "field") == is_called
  return fits and definition.container ~= "" and not kinds.is_type(definition.kind)
end

local function by_place(context, source, definitions, hints)
  local candidates = rank.with_tier(definitions, function(definition)
    for _, hint in ipairs(hints) do
      local tier = resembles(rank.owner_name(definition), hint)
      if tier then
        return tier + rank.test_penalty(source, definition)
      end
    end
    return rank.tier_by_place(source, definition)
  end)
  candidates = rank.order(source.path, candidates)
  if candidates[1] and candidates[1].tier > rank.IMPORTED then
    mark_imported(context, source, candidates)
    candidates = rank.order(source.path, candidates)
  end
  return candidates
end

function M.find_certain(context, source, text, known_owners)
  local outside, seen = nil, {}
  for _, owner in ipairs(known_owners) do
    local found, further_outside = {}, nil
    if owner.assigned_to then
      found = { module_names.assignment(context, owner, text) }
    elseif owner.module then
      found = module_names.find(context, source, owner.module, text)
      further_outside = not owner.is_guess and not modules.is_found(owner.module) and owner.module.module or nil
    elseif owner.type then
      found, further_outside = in_type(context, source, owner, text, seen)
    end
    if found[1] then
      return rank.order(source.path, found)
    end
    outside = outside or owner.outside or further_outside
  end
  return {}, outside
end

function M.find(context, source, text, known_owners, is_called)
  local found, outside = M.find_certain(context, source, text, known_owners)
  if found[1] or outside then
    return { candidates = found, outside = outside }
  end
  local hints = {}
  for _, owner in ipairs(known_owners) do
    table.insert(hints, owner.hint)
  end
  local meant = vim.tbl_filter(function(definition)
    return may_be_meant(source, definition, is_called or false)
  end, context:definitions(text, source.language))
  return { candidates = by_place(context, source, meant, hints) }
end

function M.find_static(context, source, text)
  local owned = vim.tbl_filter(function(definition)
    return definition.container ~= "" and not kinds.is_type(definition.kind)
  end, context:definitions(text, source.language))
  local cases = vim.tbl_filter(function(definition)
    return definition.kind == "case"
  end, owned)
  return { candidates = by_place(context, source, cases[1] and cases or owned, {}) }
end

return M
