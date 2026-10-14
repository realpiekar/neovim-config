local M = {}

local longest_answer_ms = 5000
local timeout_code = 124

local function start(command)
  local ok, process = pcall(vim.system, command, { text = true, timeout = longest_answer_ms })
  return ok and process or { problem = process }
end

local function finish(process)
  if process.problem then
    return { problem = process.problem }
  end
  local result = process:wait()
  if result.code == timeout_code then
    return { late = true }
  elseif result.code ~= 0 or result.signal ~= 0 then
    local complaint = vim.trim(result.stderr):match("^[^\n]+")
    return { problem = complaint or ("exit code %d, signal %d"):format(result.code, result.signal) }
  end
  return { output = vim.trim(result.stdout) }
end

function M.start_all(commands)
  local processes = vim.tbl_map(start, commands)
  return function()
    return vim.tbl_map(finish, processes)
  end
end

return M
