local sample, new_home, old_home, accepts_slower_start = unpack(arg)
local folder = vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2)))
local start_times = dofile(folder .. "/start_times.lua")

local first_pairs, more_pairs, longest_start_ms = 15, 30, 20000
local ready_file, costs_file = vim.fn.tempname(), vim.fn.tempname()
local runs, costs = {}, { [new_home] = {}, [old_home] = {} }

local function start(home)
  vim.fn.delete(ready_file)
  vim.fn.delete(costs_file)
  local began_ns = vim.uv.hrtime()
  local result = vim.system({
    "nvim", "--headless", "--startuptime", costs_file, "--cmd", "luafile " .. folder .. "/ready.lua", "src/report.lua",
  }, { cwd = sample, env = { HOME = home, READY_FILE = ready_file }, text = true, timeout = longest_start_ms }):wait()
  assert(vim.uv.fs_stat(ready_file), "nvim did not start:\n" .. result.stderr)
  table.insert(costs[home], start_times.read_costs(vim.fn.readfile(costs_file), home))
  return (tonumber(vim.fn.readfile(ready_file)[1]) - began_ns) / 1e6
end

local function measure(count)
  for index = 1, count do
    local run = {}
    if index % 2 == 0 then
      run.new_ms = start(new_home)
      run.old_ms = start(old_home)
    else
      run.old_ms = start(old_home)
      run.new_ms = start(new_home)
    end
    table.insert(runs, run)
  end
  return start_times.compare(runs)
end

local result = measure(first_pairs)
if result.added_ms > result.limit_ms / 2 then
  result = measure(more_pairs)
end
local verdict = start_times.verdict(result, accepts_slower_start == "yes")
io.stdout:write(("%s: start time, %.0f ms on origin/main, now %+.0f ms (%+.0f %%), limit %+.0f ms\n"):format(
  verdict, result.old_ms, result.added_ms, 100 * result.added_ms / result.old_ms, result.limit_ms
))
if verdict ~= "passed" then
  local largest = start_times.largest_increase(costs[new_home], costs[old_home])
  io.stdout:write(largest.name and ("largest part: %s, %+.0f ms\n"):format(largest.name, largest.added_ms) or "")
end
if verdict == "FAILED" then
  io.stdout:write("to accept the slower start once: ACCEPT_SLOWER_START=yes git push\n")
end
os.exit(verdict == "FAILED" and 1 or 0)
