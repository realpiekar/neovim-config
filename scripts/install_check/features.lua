local sample, errors_folder = unpack(arg)
local scripts = vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2))))
package.path = vim.fs.dirname(scripts) .. "/tests/?.lua;" .. package.path
local helpers = require("helpers")

local longest_wait_ms, settle_ms = 20000, 500
local source_files = {
  ["sample.py"] = { "def greet(name: str) -> str:", '    return f"Hello {name}"' },
  ["sample.swift"] = { "struct Greeting {", "    let name: String", "}" },
  ["sample.ts"] = { "export function greet(name: string): string {", "  return `Hello ${name}`;", "}" },
}
local scenarios = {
  { name = "Python file", file = "sample.py", expected = "def greet", highlighted = true },
  { name = "Swift file", file = "sample.swift", expected = "struct Greeting", highlighted = true },
  { name = "TypeScript file", file = "sample.ts", expected = "export function", highlighted = true },
  { name = "Markdown preview", file = "docs/notes.md", keys = "<Space>cm", expected = "Zażółć gęślą jaźń." },
  { name = "file picker", file = "src/report.lua", keys = "<Space><Space>", expected = "sample.swift" },
  { name = "git window", file = "src/report.lua", keys = "<Space>gt", expected = "Describe the third point" },
  { name = "diff", file = "src/report.lua", keys = "<Space>gv", expected = "fresh.lua" },
}

local is_visible = [[
  local expected, highlighted = ...
  local lines = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    vim.list_extend(lines, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false))
  end
  local active = vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil
  return (active or not highlighted) and table.concat(lines, "\n"):find(expected, 1, true) ~= nil
]]

local function start(scenario, index)
  scenario.socket = vim.fn.tempname()
  scenario.errors = ("%s/features-%d"):format(errors_folder, index)
  vim.cmd.enew()
  scenario.buf = vim.api.nvim_get_current_buf()
  scenario.job = vim.fn.jobstart({
    "nvim", "--listen", scenario.socket, "--cmd", "luafile " .. scripts .. "/install_check/messages.lua", scenario.file,
  }, {
    term = true, cwd = sample,
    env = { ERRORS_FILE = scenario.errors, XDG_STATE_HOME = vim.fn.tempname(), NVIM = "" },
  })
end

local function ask(scenario, code, ...)
  scenario.channel = scenario.channel or vim.fn.sockconnect("pipe", scenario.socket, { rpc = true })
  if vim.rpcrequest(scenario.channel, "nvim_get_mode").blocking then
    return false
  end
  return vim.rpcrequest(scenario.channel, "nvim_exec_lua", code, { ... })
end

local function wait_for(scenario, code, ...)
  local arguments = { ... }
  return vim.wait(longest_wait_ms, function()
    local ok, answer = pcall(ask, scenario, code, unpack(arguments))
    return ok and answer
  end, 50)
end

local function open(scenario)
  io.stderr:write("open ", scenario.name, "\n")
  local started = wait_for(scenario, "return vim.v.vim_did_enter == 1")
  if started and scenario.keys then
    vim.fn.chansend(scenario.job, vim.keycode(scenario.keys))
  end
  return started and wait_for(scenario, is_visible, scenario.expected, scenario.highlighted or false)
end

local function problem_of(scenario)
  if vim.uv.fs_stat(scenario.errors) then
    return ("%s shows an error:\n%s"):format(scenario.name, table.concat(vim.fn.readfile(scenario.errors), "\n"))
  elseif not scenario.opened then
    local screen = table.concat(vim.api.nvim_buf_get_lines(scenario.buf, 0, -1, false), "\n")
    return ("%s does not show %s:\n%s"):format(scenario.name, scenario.expected, vim.trim(screen))
  end
end

vim.o.columns, vim.o.lines = 170, 46
helpers.sample_repo(sample)
for name, lines in pairs(source_files) do
  helpers.write(sample .. "/" .. name, lines)
end
for index, scenario in ipairs(scenarios) do
  start(scenario, index)
end
for _, scenario in ipairs(scenarios) do
  scenario.opened = open(scenario)
end
vim.wait(settle_ms)
local problems = vim.iter(scenarios):map(problem_of):totable()
io.stderr:write(table.concat(problems, "\n"), "\n")
vim.cmd(#problems == 0 and "qall!" or "cquit!")
