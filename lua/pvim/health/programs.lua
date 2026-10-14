local packages = require("pvim.health.packages")
local processes = require("pvim.health.processes")
local M = {}

local function command_line(program)
  for _, command in ipairs(program.commands or { program.name }) do
    if vim.fn.executable(command) == 1 then
      return vim.list_extend({ command }, program.arguments or { "--version" })
    end
  end
end

local function complain(program, problem, effect, advice)
  return {
    level = program.optional and "warn" or "error",
    text = ("%s %s\n%s: %s"):format(program.name, problem, effect, program.lost),
    advice = advice,
  }
end

function M.judge(program, answer, manager)
  if not answer then
    return complain(program, "is missing", "Does not work", packages.install(program, manager))
  elseif answer.problem then
    local problem = "does not start: " .. answer.problem
    return complain(program, problem, "Does not work", packages.install(program, manager))
  end
  local version = (answer.output or ""):match("%d+%.[%d.]*%d")
  if answer.late or program.least and not version then
    return { level = "info", text = program.name .. " is installed, but did not tell its version" }
  elseif program.least and vim.version.lt(version, program.least) then
    local problem = ("%s is too old, %s or newer is needed"):format(version, program.least)
    return complain(program, problem, "May not work", packages.renew(program, manager))
  end
  return { level = "ok", text = version and program.name .. " " .. version or program.name }
end

function M.start(programs, manager)
  local commands = {}
  for _, program in ipairs(programs) do
    commands[program.name] = command_line(program)
  end
  local answers = processes.start_all(commands)
  return function()
    local answered = answers()
    return vim.tbl_map(function(program)
      return M.judge(program, answered[program.name], manager)
    end, programs)
  end
end

return M
