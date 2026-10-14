local uv = vim.uv
local M = {}

local slice_ns = 5e6
local running, slice_start

function M.fail(message, reason, lines)
  error({ message = message, reason = reason, lines = lines }, 0)
end

function M.described(problem)
  return type(problem) == "table" and problem or { message = "Unexpected problem: " .. tostring(problem) }
end

local function report_from(task, report)
  vim.schedule(function()
    if not task.stopped then
      report()
    end
  end)
end

function M.start(work, cb)
  local task = { on_stop = {} }
  local thread = coroutine.create(function()
    local ok, result = xpcall(work, M.described)
    report_from(task, function()
      if ok then
        cb(result)
      else
        cb(nil, result.message, result.reason, result.lines)
      end
    end)
  end)
  function task.resume(...)
    if not task.stopped then
      running, slice_start = task, uv.hrtime()
      coroutine.resume(thread, ...)
    end
  end
  task.resume()
  return {
    stop = function()
      task.stopped = true
      for cancel in pairs(task.on_stop) do
        cancel()
      end
    end,
  }
end

function M.current()
  return running
end

function M.report(report)
  report_from(running, report)
end

function M.await(begin)
  begin(vim.schedule_wrap(running.resume))
  return coroutine.yield()
end

function M.pause(ms)
  M.await(function(done)
    vim.defer_fn(done, ms)
  end)
end

function M.breathe()
  if uv.hrtime() - slice_start > slice_ns then
    M.pause(1)
  end
end

return M
