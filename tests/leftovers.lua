local M = {}

local function run(command, options, is_running)
  local process = vim.system(command, options)
  if is_running then
    local started = vim.wait(20000, is_running, 5)
    vim.uv.kill(-process.pid, "sigkill")
    assert(started, "the program did not start")
  end
  return process:wait()
end

function M.of(command, opts)
  opts = opts or {}
  local folder = vim.fn.tempname()
  vim.fn.mkdir(folder)
  local environment = vim.tbl_extend("force", { TMPDIR = folder }, opts.env or {})
  local result = run(command, { detach = true, env = environment, text = true }, opts.kill_when)
  assert(opts.kill_when and result.signal == 9 or result.code == 0 and result.signal == 0, result.stderr)
  return vim.fn.glob(folder .. "/**", true, true)
end

return M
