local content = require("symbols.build.content")
local paths = require("navigation.modules.paths")

local M = {}

M.PROVEN, M.LIKELY, M.SAME_FILE, M.IMPORTED, M.SAME_FOLDER, M.PROJECT = 1, 2, 3, 4, 5, 6

local penalty_of_tests = 0.5

function M.owner_name(definition)
  return definition.container:match("[^.]+$") or ""
end

function M.with_tier(definitions, tier)
  return vim.tbl_map(function(definition)
    return vim.tbl_extend("force", definition, { tier = type(tier) == "function" and tier(definition) or tier })
  end, definitions)
end

function M.test_penalty(source, definition)
  return content.is_test(definition.path) and not content.is_test(source.path) and penalty_of_tests or 0
end

function M.tier_by_place(source, definition)
  if definition.path == source.path then
    return M.SAME_FILE
  end
  local in_folder = paths.parent(definition.path) == paths.parent(source.path)
  return (in_folder and M.SAME_FOLDER or M.PROJECT) + M.test_penalty(source, definition)
end

local function distance(from, to)
  local one, other = vim.split(from, "/"), vim.split(to, "/")
  local common = 0
  while one[common + 1] and one[common + 1] == other[common + 1] do
    common = common + 1
  end
  return #one + #other - 2 * common
end

local function comes_first(source_path)
  return function(one, other)
    if one.tier ~= other.tier then
      return one.tier < other.tier
    end
    local one_distance, other_distance = distance(source_path, one.path), distance(source_path, other.path)
    if one_distance ~= other_distance then
      return one_distance < other_distance
    elseif one.path ~= other.path then
      return one.path < other.path
    elseif (one.kind == "object") ~= (other.kind == "object") then
      return other.kind == "object"
    elseif one.row ~= other.row then
      return one.row < other.row
    end
    return one.column < other.column
  end
end

function M.order(source_path, candidates)
  local kept, seen = {}, {}
  table.sort(candidates, comes_first(source_path))
  for _, candidate in ipairs(candidates) do
    local key = table.concat({ candidate.path, candidate.container, candidate.name }, "\0")
    if not seen[key] then
      seen[key] = true
      table.insert(kept, candidate)
    end
  end
  return kept
end

function M.best(candidates)
  return vim.tbl_filter(function(candidate)
    return candidate.tier == candidates[1].tier
  end, candidates)
end

return M
