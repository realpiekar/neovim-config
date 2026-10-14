local uv = vim.uv
local M = {}

local slice_ns = 8e6
local slice_end = 0

function M.pause()
  local must_pause = uv.hrtime() > slice_end and coroutine.running() ~= nil
  if must_pause then
    coroutine.yield()
  end
  return must_pause
end

function M.wait_until(condition)
  while not condition() do
    coroutine.yield()
  end
end

function M.run(work, done, is_wanted)
  local thread = coroutine.create(work)
  local stopped = false
  local function step()
    if stopped or is_wanted and not is_wanted() then
      return
    end
    slice_end = uv.hrtime() + slice_ns
    local ok, result = coroutine.resume(thread)
    assert(ok, ok or debug.traceback(thread, result))
    if coroutine.status(thread) == "dead" then
      done(result)
    else
      vim.defer_fn(step, 1)
    end
  end
  step()
  return {
    stop = function()
      stopped = true
    end,
  }
end

return M
