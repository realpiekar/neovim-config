local M = {}

local least_limit_ms, limit_share = 15, 0.25

local function quantile(values, share)
  local sorted = vim.list_slice(values)
  table.sort(sorted)
  return sorted[math.ceil(#sorted * share)]
end

local function median(values)
  return quantile(values, 0.5)
end

local function quiet_time(times)
  return quantile(times, 0.2)
end

function M.compare(runs)
  local old_ms, added_ms = {}, {}
  for index, run in ipairs(runs) do
    old_ms[index], added_ms[index] = run.old_ms, run.new_ms - run.old_ms
  end
  local quiet_ms = quiet_time(old_ms)
  return { old_ms = quiet_ms, added_ms = median(added_ms), limit_ms = math.max(least_limit_ms, quiet_ms * limit_share) }
end

function M.verdict(result, accepts_slower_start)
  if result.added_ms <= result.limit_ms then
    return "passed"
  end
  return accepts_slower_start and "accepted" or "FAILED"
end

function M.read_costs(lines, home)
  local costs = {}
  for _, line in ipairs(lines) do
    local own_ms, name = line:match("^[%d.]+%s+[%d. ]-([%d.]+): (.+)$")
    if own_ms then
      name = name:gsub(vim.pesc(home), "~")
      costs[name] = (costs[name] or 0) + tonumber(own_ms)
    end
  end
  return costs
end

local function costs_of(name, runs)
  return median(vim.tbl_map(function(costs)
    return costs[name] or 0
  end, runs))
end

function M.largest_increase(new_runs, old_runs)
  local largest = { added_ms = 0 }
  for name in vim.spairs(new_runs[1]) do
    local added_ms = costs_of(name, new_runs) - costs_of(name, old_runs)
    if added_ms > largest.added_ms then
      largest = { name = name, added_ms = added_ms }
    end
  end
  return largest
end

return M
