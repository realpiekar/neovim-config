local script = vim.fs.abspath(debug.getinfo(1, "S").source:sub(2))
local folder = vim.fs.dirname(script)
local parallel_suites = 3
local overdue_timers_ms, longest_wait_for_programs_ms = 20, 5000

local function wait_for_programs()
  vim.wait(overdue_timers_ms)
  vim.wait(longest_wait_for_programs_ms, function()
    return not vim.api.nvim_get_proc_children(vim.fn.getpid())[1]
  end, 10)
end

local function finish(succeeded)
  vim.cmd.cquit({ count = succeeded and 0 or 1 })
end

local function run_suite(suite, filter)
  vim.opt.rtp:prepend(vim.fs.dirname(folder))
  package.path = folder .. "/?.lua;" .. package.path
  vim.env.XDG_STATE_HOME = vim.fn.tempname()
  vim.o.verbose = 0
  require("helpers")
  local passed, failed = 0, 0
  for name, test in vim.spairs(dofile(vim.fs.joinpath(folder, suite .. "_test.lua"))) do
    local title = suite .. ": " .. name
    if title:find(filter, 1, true) then
      local ok, problem = xpcall(test, debug.traceback)
      if ok then
        passed = passed + 1
      else
        failed = failed + 1
        io.stderr:write("FAILED ", title, "\n", problem, "\n\n")
      end
    end
  end
  io.stdout:write(("%d passed, %d failed\n"):format(passed, failed))
  wait_for_programs()
  finish(failed == 0)
end

local function report(suite, result, totals)
  local passed, failed = result.stdout:match("(%d+) passed, (%d+) failed\n$")
  totals.passed = totals.passed + (tonumber(passed) or 0)
  totals.failed = totals.failed + (tonumber(failed) or 0)
  if result.code ~= 0 then
    io.stderr:write(result.stderr)
  end
  if not passed then
    totals.failed = totals.failed + 1
    io.stderr:write(("FAILED %s: nvim stopped with code %d, signal %d\n\n"):format(suite, result.code, result.signal))
  end
end

local function run_all(filter)
  local waiting = vim.tbl_map(function(file)
    return (vim.fs.basename(file):gsub("_test%.lua$", ""))
  end, vim.fn.glob(folder .. "/*_test.lua", true, true))
  local totals, running = { passed = 0, failed = 0 }, 0
  local function start_next()
    local suite = table.remove(waiting, 1)
    if not suite then
      return
    end
    running = running + 1
    local command = { vim.v.progpath, "--clean", "--headless", "-l", script, "--suite", suite, filter }
    vim.system(command, { text = true }, vim.schedule_wrap(function(result)
      report(suite, result, totals)
      running = running - 1
      start_next()
    end))
  end
  for _ = 1, parallel_suites do
    start_next()
  end
  vim.wait(600000, function()
    return running == 0
  end, 20)
  io.stdout:write(("%d passed, %d failed\n"):format(totals.passed, totals.failed + running))
  finish(totals.failed + running == 0 and totals.passed > 0)
end

if arg[1] == "--suite" then
  run_suite(arg[2], arg[3] or "")
else
  run_all(arg[1] or "")
end
