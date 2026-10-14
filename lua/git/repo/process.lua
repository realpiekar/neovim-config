local uv = vim.uv
local environment = require("git.environment")
local task = require("git.repo.task")
local M = {}

local max_parallel = 8
local read_silence = 60000
local action_silence = 15 * 60000
local exit_grace = 300
local kill_grace = 3000
local own_group = vim.fn.has("win32") == 0

local base_command = {
  "--no-pager", "-c", "core.quotePath=false", "-c", "color.ui=never", "-c", "i18n.logOutputEncoding=UTF-8",
  "-c", "log.showSignature=false", "-c", "log.showRoot=true", "-c", "log.follow=false",
  "-c", "diff.autoRefreshIndex=false",
}
local reading_variables = { GIT_OPTIONAL_LOCKS = "0", GIT_LITERAL_PATHSPECS = "1" }
local unattended_variables = {
  GIT_TERMINAL_PROMPT = "0", GIT_ASKPASS = "", SSH_ASKPASS_REQUIRE = "never", GCM_INTERACTIVE = "never",
  GIT_EDITOR = "true", GIT_SEQUENCE_EDITOR = "true", LANGUAGE = "en",
}

local version

local function environment_list(extra)
  local list = {}
  for name, value in pairs(vim.tbl_extend("force", environment.clean(), unattended_variables, extra)) do
    list[#list + 1] = name .. "=" .. value
  end
  return list
end

local function git_job(cwd, args, opts)
  return {
    cwd = cwd,
    args = vim.list_extend(vim.list_slice(base_command), args),
    env = environment_list(opts.env),
    silence = opts.silence,
    input = opts.input,
  }
end

local function close(...)
  for _, handle in ipairs({ ... }) do
    if not handle:is_closing() then
      handle:close()
    end
  end
end

local function start_problem(job, problem)
  if not uv.fs_stat(job.cwd) then
    return "This folder is gone: " .. job.cwd
  end
  return "Git could not be started: " .. tostring(problem)
end

local function finish(process)
  if process.timer:is_closing() then
    return
  end
  close(process.stdout, process.stderr, process.timer)
  process.on_exit({
    code = process.code, stdout = table.concat(process.out), stderr = table.concat(process.err), silent = process.silent,
  })
end

local function finish_later(process)
  process.timer:start(exit_grace, 0, function()
    finish(process)
  end)
end

local function has_said_everything(process)
  return process.code and process.stdout:is_closing() and process.stderr:is_closing()
end

local function exited(process, code, signal)
  process.handle:close()
  process.code = signal ~= 0 and 128 + signal or code
  if has_said_everything(process) then
    finish(process)
  else
    finish_later(process)
  end
end

local function terminate(process)
  if not process.handle:is_closing() and uv.kill(-process.pid, "sigterm") ~= 0 then
    process.handle:kill("sigterm")
  end
end

local function give_up(process)
  process.silent = true
  terminate(process)
  process.timer:start(kill_grace, 0, function()
    uv.kill(-process.pid, "sigkill")
  end)
end

local function expect_more(process)
  if process.code then
    finish_later(process)
  else
    process.timer:start(process.silence, 0, function()
      give_up(process)
    end)
  end
end

local function listen(process, pipe, sink)
  pipe:read_start(function(_, data)
    if data then
      sink(data)
      if not process.silent then
        expect_more(process)
      end
      return
    end
    close(pipe)
    if has_said_everything(process) then
      finish(process)
    end
  end)
end

local function appending_to(chunks)
  return function(data)
    chunks[#chunks + 1] = data
  end
end

local function spawn(job, on_exit)
  local stdin = job.input and uv.new_pipe()
  local process = {
    stdout = uv.new_pipe(), stderr = uv.new_pipe(), timer = uv.new_timer(),
    out = {}, err = {}, silent = false, silence = job.silence, on_exit = on_exit,
  }
  process.handle, process.pid = uv.spawn("git", {
    args = job.args, cwd = job.cwd, env = job.env, detached = own_group, hide = true,
    stdio = { stdin, process.stdout, process.stderr },
  }, function(code, signal)
    exited(process, code, signal)
  end)
  if not process.handle then
    process.code, process.err = 127, { start_problem(job, process.pid) }
    close(stdin)
    finish(process)
    return
  end
  if stdin then
    stdin:write(job.input, function()
      close(stdin)
    end)
  end
  expect_more(process)
  listen(process, process.stdout, job.sink or appending_to(process.out))
  listen(process, process.stderr, appending_to(process.err))
  return function()
    terminate(process)
  end
end

local function launch(owner, job, on_exit)
  local cancel
  cancel = spawn(job, function(result)
    if cancel then
      owner.on_stop[cancel] = nil
    end
    on_exit(result)
  end)
  if cancel then
    owner.on_stop[cancel] = true
  end
end

local function soon(work)
  local timer = uv.new_timer()
  timer:start(1, 0, function()
    timer:close()
    work()
  end)
end

function M.gather(jobs)
  if #jobs == 0 then
    return {}
  end
  local owner = task.current()
  return task.await(function(done)
    local results, left, next_job = {}, #jobs, 0
    local function launch_next()
      next_job = next_job + 1
      local slot = next_job
      if slot > #jobs or owner.stopped then
        return
      end
      launch(owner, jobs[slot], function(result)
        results[slot], left = result, left - 1
        if left == 0 then
          done(results)
        else
          launch_next()
        end
      end)
      if slot < max_parallel then
        soon(launch_next)
      end
    end
    launch_next()
  end)
end

function M.stream(job)
  local chunks, result, wake = {}, nil, nil
  local function notify()
    if wake then
      local resume = wake
      wake = nil
      resume()
    end
  end
  job.sink = function(data)
    chunks[#chunks + 1] = data
    notify()
  end
  launch(task.current(), job, function(finished)
    result = finished
    notify()
  end)
  return function()
    if #chunks == 0 and not result then
      task.await(function(done)
        wake = done
      end)
    end
    local data = table.concat(chunks)
    chunks = {}
    return data, result
  end
end

function M.message_of(result)
  local lines = {}
  for line in ((result.stderr or "") .. "\n" .. (result.stdout or "")):gmatch("[^\n]+") do
    line = line:gsub("\27%[[%d;?]*%a", ""):gsub("\r+$", ""):gsub("^.*\r", ""):gsub("%s+$", "")
    line = line:gsub("^fatal: ", ""):gsub("^error: ", ""):gsub("^hint: ?", "")
    if line ~= "" then
      lines[#lines + 1] = line
    end
  end
  if result.silent then
    table.insert(lines, 1, "Git was stopped because it did not answer for a long time.")
  end
  if #lines == 0 and result.code ~= 0 then
    return "Git failed with code " .. result.code .. "."
  end
  return table.concat(lines, "\n")
end

function M.must(result, reason)
  if result.code ~= 0 then
    task.fail(M.message_of(result), reason)
  end
  return result
end

function M.output(result)
  return M.must(result).stdout
end

function M.line(result)
  if result.code == 0 then
    return (result.stdout:gsub("\n$", ""))
  end
end

function M.command(cwd, args, opts)
  opts = opts or {}
  return git_job(cwd, args, {
    env = vim.tbl_extend("force", reading_variables, opts.env or {}), silence = read_silence, input = opts.input,
  })
end

function M.run(cwd, args, opts)
  return M.gather({ M.command(cwd, args, opts) })[1]
end

function M.read(repo, args)
  return M.output(M.run(repo.root, args))
end

function M.act(repo, args, opts)
  opts = opts or {}
  return M.gather({ git_job(opts.cwd or repo.root, args, {
    env = opts.env or {}, silence = opts.silence or action_silence, input = opts.input,
  }) })[1]
end

function M.read_version(dir)
  if version then
    return
  end
  local major, minor = M.output(M.run(dir, { "version" })):match("(%d+)%.(%d+)")
  version = { tonumber(major), tonumber(minor) }
end

function M.at_least(major, minor)
  return version[1] > major or version[1] == major and version[2] >= minor
end

return M
