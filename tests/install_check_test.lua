local helpers = require("helpers")
local tests = {}
local scripts = vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2)))) .. "/scripts"
local start_times = dofile(scripts .. "/install_check/start_times.lua")

local function runs(old_times, new_times)
  return vim.iter(ipairs(old_times)):map(function(index, old_ms)
    return { old_ms = old_ms, new_ms = new_times[index] }
  end):totable()
end

local function is_slower(old_times, new_times)
  local result = start_times.compare(runs(old_times, new_times))
  return result.added_ms > result.limit_ms
end

tests["a start that takes clearly longer is over the limit"] = function()
  assert(is_slower({ 100, 101, 99, 102, 100 }, { 160, 161, 159, 162, 160 }))
  assert(not is_slower({ 100, 101, 99, 102, 100 }, { 120, 121, 119, 122, 120 }))
end

tests["a few milliseconds of a very fast start do not matter"] = function()
  assert(not is_slower({ 20, 21, 20 }, { 34, 35, 34 }))
  assert(is_slower({ 20, 21, 20 }, { 37, 38, 37 }))
end

tests["a busy machine slows down both versions and does not change the result"] = function()
  local result = start_times.compare(runs({ 100, 300, 101, 500, 99 }, { 102, 303, 400, 502, 100 }))
  helpers.equal({ old_ms = 99, added_ms = 2, limit_ms = 24.75 }, result)
end

tests["a slower start stops the push unless it is accepted"] = function()
  local slower, usual = { added_ms = 60, limit_ms = 25 }, { added_ms = 10, limit_ms = 25 }
  helpers.equal({ "FAILED", "accepted", "passed", "passed" }, {
    start_times.verdict(slower, false), start_times.verdict(slower, true),
    start_times.verdict(usual, false), start_times.verdict(usual, true),
  })
end

local function costs(init_ms)
  return start_times.read_costs({
    "times in msec",
    " clock   self+sourced   self:  sourced script",
    "000.214  000.211: event init",
    "002.113  000.080  000.076: require('vim.inspect')",
    ("053.488  048.626  %07.3f: sourcing /home/ann/.config/nvim/init.lua"):format(init_ms),
    "054.000  000.100  000.100: sourcing nvim_exec2()",
    "055.000  000.200  000.200: sourcing nvim_exec2()",
  }, "/home/ann")
end

tests["the time of every module is read from the log of nvim"] = function()
  helpers.equal({
    ["event init"] = 0.211, ["require('vim.inspect')"] = 0.076,
    ["sourcing ~/.config/nvim/init.lua"] = 0.6, ["sourcing nvim_exec2()"] = 0.3,
  }, vim.tbl_map(function(own_ms)
    return tonumber(("%.3f"):format(own_ms))
  end, costs(0.6)))
end

tests["the module that costs most is named"] = function()
  local largest = start_times.largest_increase({ costs(60), costs(61), costs(200) }, { costs(1), costs(2), costs(1) })
  helpers.equal({ name = "sourcing ~/.config/nvim/init.lua", added_ms = 60 }, largest)
  helpers.equal({ added_ms = 0 }, start_times.largest_increase({ costs(1) }, { costs(1) }))
end

tests["only errors are recorded"] = function()
  local errors = vim.fn.tempname()
  local result = vim.system({
    vim.v.progpath, "--clean", "--headless", "--cmd", "luafile " .. scripts .. "/install_check/messages.lua",
    "-c", "lua print('fine')", "-c", "lua vim.notify('careful', vim.log.levels.WARN)",
    "-c", "lua vim.notify('notified', vim.log.levels.ERROR)", "-c", "lua error('thrown', 0)",
    "-c", "lua vim.api.nvim_echo({ { 'painted', 'ErrorMsg' } }, true, {})", "-c", "silent! nosuchcommand", "-c", "qall!",
  }, { env = { ERRORS_FILE = errors }, text = true }):wait()
  helpers.equal(0, result.code)
  local text = table.concat(vim.fn.readfile(errors), "\n")
  for _, expected in ipairs({ "notified", "thrown", "painted" }) do
    assert(text:find(expected, 1, true), text)
  end
  assert(not text:find("fine", 1, true) and not text:find("careful", 1, true) and not text:find("nosuch", 1, true), text)
end

local function run_check(connection_code, host, extra_env)
  local dir = helpers.empty_repo()
  assert(vim.system({ "cp", "-R", scripts, dir .. "/scripts" }):wait().code == 0)
  helpers.write(dir .. "/tests/helpers.lua", {})
  helpers.commit(dir, "Add the check")
  if host then
    helpers.git(dir, "config", "pvim.checkHost", host)
  end
  local bin = vim.fn.tempname()
  for name, command in pairs({
    ssh = 'echo "arguments: $*"; cat > /dev/null & exit ' .. connection_code, nvim = "echo v1.2.3", fzf = "echo 1.2.3", ["tree-sitter"] = "echo 1.2.3",
  }) do
    helpers.write(bin .. "/" .. name, { "#!/bin/sh", command })
    vim.uv.fs_chmod(bin .. "/" .. name, tonumber("755", 8))
  end
  local env = vim.tbl_extend("error", { PATH = bin .. ":" .. vim.env.PATH, GIT_CONFIG_GLOBAL = "/dev/null" }, extra_env or {})
  return vim.system({ dir .. "/scripts/install_check.sh" }, { env = env, text = true, timeout = 20000 }):wait()
end

tests["without a server the check is skipped in one line"] = function()
  local result = run_check(0)
  helpers.equal(2, result.code)
  helpers.equal("install check skipped: no server, set it with: git config pvim.checkHost HOST\n", result.stderr)
end

tests["an unreachable server is a warning, a failed check is not"] = function()
  local result = run_check(255, "example.invalid")
  helpers.equal(2, result.code)
  helpers.equal("install check skipped: the server cannot be reached\n", result.stderr)
  helpers.equal(1, run_check(1, "example.invalid").code)
  helpers.equal(0, run_check(0, "example.invalid").code)
end

tests["a slower start is accepted for one push, by the environment"] = function()
  local function last_argument(result)
    return result.stdout:match("arguments: [^\n]* (%S+)\n")
  end
  helpers.equal("no", last_argument(run_check(0, "example.invalid", { ACCEPT_SLOWER_START = "" })))
  helpers.equal("yes", last_argument(run_check(0, "example.invalid", { ACCEPT_SLOWER_START = "yes" })))
end

return tests
