local M = {}

local order = { outside = 1, ["scope.class"] = 2, ["scope.type"] = 2, scope = 3, ["scope.function"] = 3, declaration = 4 }
local passed_through = { outside = true, declaration = true }

local Tree = {}
Tree.__index = Tree

local function comes_first(one, other)
  if one.start ~= other.start then
    return one.start < other.start
  elseif one.finish ~= other.finish then
    return one.finish > other.finish
  end
  return order[one.kind] < order[other.kind]
end

function M.is_region(kind)
  return order[kind] ~= nil
end

function M.scope_of(region)
  while region and passed_through[region.kind] do
    region = region.parent
  end
  return region
end

function M.build(regions)
  table.sort(regions, comes_first)
  local root = { kind = "scope.function", start = 0, finish = math.huge }
  local container = root
  for _, region in ipairs(regions) do
    while region.start >= container.finish do
      container = container.container
    end
    region.container = container
    region.parent = container
    if region.kind == "outside" then
      region.parent = M.scope_of(container).parent or root
    end
    container = region
  end
  return setmetatable({ root = root, regions = regions }, Tree)
end

function Tree:at(position)
  local low, high = 0, #self.regions
  while low < high do
    local middle = math.ceil((low + high) / 2)
    if self.regions[middle].start <= position then
      low = middle
    else
      high = middle - 1
    end
  end
  local region = self.regions[low] or self.root
  while position >= region.finish do
    region = region.container
  end
  return region
end

return M
