local config_root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(arg[0]))))
vim.opt.rtp:prepend(config_root)

local index = require("symbols.build.index")
local lock = require("symbols.build.lock")

local nice = 15

local function stop_with_the_editor()
  local input = vim.uv.new_pipe()
  input:open(0)
  input:read_start(function(_, data)
    if not data then
      os.exit(1)
    end
  end)
end

local function report(progress)
  io.stdout:write(vim.json.encode(progress), "\n")
  io.stdout:flush()
end

local root, runtime_path, directory = arg[1], arg[2], arg[3]
vim.o.runtimepath = config_root .. "," .. runtime_path
vim.uv.os_setpriority(vim.uv.os_getpid(), nice)
stop_with_the_editor()
vim.fn.mkdir(directory, "p")
if lock.take(directory) then
  local ok, problem = pcall(index.update, root, directory, report)
  lock.release(directory)
  if not ok then
    io.stderr:write(problem, "\n")
    os.exit(1)
  end
end
