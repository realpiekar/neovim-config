local nodes = require("navigation.resolve.nodes")
local rank = require("navigation.resolve.rank")
local resolve = require("navigation.resolve")

local M = {}

M.OURS, M.UNSURE, M.FOREIGN = "ours", "unsure", "foreign"

local decided_per_place = { label = true, member = true }

local function is_target(targets, candidate)
  return vim.iter(targets):any(function(target)
    return target.path == candidate.path and target.name == candidate.name and target.container == candidate.container
  end)
end

local function has_member(targets)
  return vim.iter(targets):any(function(target)
    return target.container ~= ""
  end)
end

local function compare(found, targets, is_member_access)
  local candidates = found.candidates
  local best = candidates[1] and rank.best(candidates) or {}
  local is_certain = best[1] and (best[1].tier <= rank.LIKELY or not is_member_access)
  if found.outside then
    return M.FOREIGN
  elseif vim.iter(best):any(function(candidate) return is_target(targets, candidate) end) then
    return is_certain and M.OURS or M.UNSURE
  elseif is_certain or not is_member_access or not has_member(targets) then
    return M.FOREIGN
  end
  return M.UNSURE
end

local function is_certain_without_asking(symbol, targets)
  if targets[1] then
    return nil
  end
  local is_local = symbol and symbol.reach == "local" and symbol.definitions[1]
  return is_local and M.FOREIGN or M.OURS
end

function M.new(context, targets, budget_s)
  local only_top_level = not has_member(targets)
  local spent_s, by_symbol = 0, setmetatable({}, { __mode = "k" })

  local function ask(source, node, is_member_access)
    local started_s = os.clock()
    local answer = compare(resolve.find(context, source, node), targets, is_member_access)
    spent_s = spent_s + os.clock() - started_s
    return answer
  end

  return function(source, node, symbol)
    local is_shared = symbol and not decided_per_place[symbol.reach]
    local is_member_access = not is_shared or nodes.name_in(node:parent() or node):equal(node)
    local known = is_certain_without_asking(symbol, targets)
    if known then
      return known
    elseif not is_shared and only_top_level and not resolve.may_be_in_module(source, node) then
      return M.FOREIGN
    elseif not is_shared and spent_s > budget_s then
      return M.UNSURE
    end
    local shared_by = is_shared and symbol or resolve.meaning_of_receiver(context, source, node)
    if shared_by and by_symbol[shared_by] then
      return by_symbol[shared_by]
    end
    local answer = ask(source, node, is_member_access)
    if shared_by then
      by_symbol[shared_by] = answer
    end
    return answer
  end
end

return M
