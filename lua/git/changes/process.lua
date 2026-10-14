local environment = require("git.environment")
local M = {}

function M.resume(thread, ...)
  assert(coroutine.resume(thread, ...))
end

function M.start(fn)
  M.resume(coroutine.create(function()
    local ok, problem = pcall(fn)
    if not ok then
      vim.notify(tostring(problem), vim.log.levels.ERROR)
    end
  end))
end

function M.run(root, args, opts)
  opts = opts or {}
  local thread = coroutine.running()
  vim.system(vim.list_extend({ "git", "--no-optional-locks", "-C", root }, args), {
    stdin = opts.stdin,
    env = vim.tbl_extend("force", environment.clean(), opts.env or {}),
    clear_env = true,
  }, vim.schedule_wrap(function(result)
    M.resume(thread, result)
  end))
  return coroutine.yield()
end

function M.git(root, args, opts)
  local result = M.run(root, args, opts)
  if result.code ~= 0 then
    local problem = vim.trim(result.stderr)
    error(problem ~= "" and problem or ("git %s: exit code %d"):format(args[1], result.code), 0)
  end
  return result.stdout
end

function M.join(...)
  return vim.iter({ ... }):flatten():totable()
end

return M
