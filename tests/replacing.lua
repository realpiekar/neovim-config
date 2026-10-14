local M = {}

function M.with_values(owner, values, action)
  local previous = {}
  for name, value in pairs(values) do
    previous[name] = { owner[name] }
    owner[name] = value
  end
  local ok, problem = xpcall(action, debug.traceback)
  for name in pairs(values) do
    owner[name] = previous[name][1]
  end
  assert(ok, problem)
end

return M
