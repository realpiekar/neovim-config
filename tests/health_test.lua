local helpers = require("helpers")
local disk = require("pvim.health.disk")
local languages = require("pvim.health.languages")
local packages = require("pvim.health.packages")
local plugins = require("pvim.health.plugins")
local programs = require("pvim.health.programs")
local requirements = require("pvim.health.requirements")
local terminal = require("pvim.health.terminal")

local tests = {}

local searcher = {
  name = "searcher", least = "1.10", lost = "searching",
  packages = { brew = "searcher", apt = "searcher-bin", pacman = "searcher" }, page = "https://searcher.example",
}
local formatter = vim.tbl_extend("force", searcher, { name = "formatter", optional = true })

local function installed_with(...)
  local present = { ... }
  return function(command)
    return vim.list_contains(present, command)
  end
end

local function levels(findings)
  return vim.tbl_map(function(finding)
    return finding.level
  end, findings)
end

local function with_environment(changes, action)
  local previous = vim.fn.environ()
  for name, value in pairs(changes) do
    vim.env[name] = value
  end
  local ok, problem = pcall(action)
  for name in pairs(changes) do
    vim.env[name] = previous[name]
  end
  assert(ok, problem)
end

tests["a missing program names what is lost and the command that installs it"] = function()
  helpers.equal({
    level = "error", text = "searcher is missing\nDoes not work: searching", advice = "Run `sudo apt install searcher-bin`",
  }, programs.judge(searcher, nil, "apt"))
  helpers.equal({
    level = "warn", text = "formatter is missing\nDoes not work: searching", advice = "Run `brew install searcher`",
  }, programs.judge(formatter, nil, "brew"))
end

tests["an old program is renewed from its page where packages stay old"] = function()
  local text = "searcher 1.9.2 is too old, 1.10 or newer is needed\nMay not work: searching"
  local answer = { output = "searcher version 1.9.2 (debian)" }
  helpers.equal({ level = "error", text = text, advice = "Install it from https://searcher.example" },
    programs.judge(searcher, answer, "apt"))
  helpers.equal({ level = "error", text = text, advice = "Run `sudo pacman -Syu searcher`" },
    programs.judge(searcher, answer, "pacman"))
end

tests["a program is judged by what it answered"] = function()
  helpers.equal({ level = "ok", text = "searcher 1.10.0" }, programs.judge(searcher, { output = "v1.10.0" }, "apt"))
  local silent = { level = "info", text = "searcher is installed, but did not tell its version" }
  helpers.equal(silent, programs.judge(searcher, { late = true }, "apt"))
  helpers.equal(silent, programs.judge(searcher, { output = "development build" }, "apt"))
  local broken = programs.judge(searcher, { problem = "node: not found" }, "apt")
  helpers.equal({ "error", "searcher does not start: node: not found\nDoes not work: searching" }, { broken.level, broken.text })
end

tests["the package manager is found and an unknown one leads to the page"] = function()
  helpers.equal("brew", packages.manager(true, installed_with("apt")))
  helpers.equal("dnf", packages.manager(false, installed_with("dnf", "brew")))
  helpers.equal(nil, packages.manager(false, installed_with("zypper")))
  helpers.equal("Install it from https://searcher.example", packages.install(searcher, nil))
  helpers.equal("Install it from https://searcher.example", packages.install(searcher, "dnf"))
end

tests["missing, broken and unanswered parsers are told apart"] = function()
  local usable = { misfits = {}, checked = 1 }
  local findings = languages.judge({ "go", "rust", "sql", "swift" }, {
    go = usable, sql = { parser_problem = "wrong architecture", misfits = {}, checked = 0 },
    swift = { late = true, misfits = {}, checked = 0 },
  })
  helpers.equal({ "ok", "error", "error", "info", "ok" }, levels(findings))
  helpers.equal("Parsers: go", findings[1].text)
  assert(vim.startswith(findings[2].text, "Missing parsers: rust\nDoes not work: syntax colours"))
  helpers.equal("Run `:TSInstall rust`", findings[2].advice[1])
  assert(vim.startswith(findings[3].text, "The sql parser does not load: wrong architecture\n"))
  helpers.equal({ "ok", "ok" }, levels(languages.judge({ "go" }, { go = usable })))
end

tests["an own query that does not fit its parser is found"] = function()
  local root, runtimepath = vim.fn.tempname(), vim.o.runtimepath
  helpers.write(root .. "/queries/lua/good.scm", { "(identifier) @name" })
  helpers.write(root .. "/queries/lua/stale.scm", { "(no_such_node) @name" })
  vim.opt.runtimepath:prepend(root)
  local ok, findings = pcall(languages.start(root, { "lua" }))
  vim.o.runtimepath = runtimepath
  assert(ok, findings)
  helpers.equal({ "ok", "error" }, levels(findings))
  assert(vim.startswith(findings[2].text, "queries/lua/stale.scm does not fit the lua parser: "), findings[2].text)
  assert(findings[2].text:find("no_such_node", 1, true), findings[2].text)
end

tests["plugins are compared with the lock file"] = function()
  local root, folder, commits, lock = vim.fn.tempname(), vim.fn.tempname(), {}, {}
  for _, name in ipairs({ "current", "moved", "unused" }) do
    helpers.write(helpers.empty_repo(folder .. "/" .. name) .. "/init.lua", { name })
    commits[name] = helpers.commit(folder .. "/" .. name, "Add the plugin")
  end
  lock.current, lock.moved, lock.absent = { commit = commits.current }, { commit = commits.current }, { commit = "1234" }
  helpers.write(root .. "/lazy-lock.json", { vim.json.encode(lock) })
  helpers.equal({
    { level = "error", text = "Missing plugins: absent\nDoes not work: their windows, keys and colours", advice = "Run `:Lazy install`" },
    {
      level = "warn", text = "Not at the commit from lazy-lock.json: moved\nMay not work: anything these plugins do",
      advice = "Run `:Lazy restore`",
    },
    { level = "warn", text = "No longer used, only taking space: unused", advice = "Run `:Lazy clean`" },
  }, plugins.start(root, folder)())
  helpers.equal({ "ok" }, levels(plugins.judge({ current = "12" }, { current = "12" })))
end

tests["the clipboard program depends on the desktop"] = function()
  helpers.equal({ level = "ok", text = "Clipboard through pbcopy" }, terminal.judge_clipboard("pbcopy", {}, "brew"))
  local wayland = terminal.judge_clipboard("", { WAYLAND_DISPLAY = "wayland-0", DISPLAY = ":0" }, "dnf")
  helpers.equal({ "warn", "Run `sudo dnf install wl-clipboard`" }, { wayland.level, wayland.advice })
  helpers.equal("Run `sudo apt install xclip`", terminal.judge_clipboard("", { DISPLAY = ":0" }, "apt").advice)
  assert(terminal.judge_clipboard("", {}, "apt").advice:find("OSC 52", 1, true))
end

tests["colours and icons are only vouched for where they can be known"] = function()
  local ghostty, unknown = { TERM = "xterm-ghostty" }, { TERM = "xterm-256color" }
  helpers.equal("ok", terminal.judge_colour(ghostty).level)
  helpers.equal("ok", terminal.judge_colour({ COLORTERM = "truecolor" }).level)
  helpers.equal("info", terminal.judge_colour(unknown).level)
  helpers.equal("ok", terminal.judge_icons(ghostty, nil, "brew").level)
  helpers.equal("ok", terminal.judge_icons(unknown, "HackNerdFont-Regular.ttf", "brew").level)
  helpers.equal("info", terminal.judge_icons({ SSH_CONNECTION = "a 1 b 2" }, nil, "apt").level)
  local missing = terminal.judge_icons(unknown, nil, "brew")
  helpers.equal({ "warn", "Run `brew install --cask font-symbols-only-nerd-font`" }, { missing.level, missing.advice[1] })
end

tests["a used up watch limit is doubled and other failures are shown as they are"] = function()
  local function limit()
    return 1048576
  end
  helpers.equal("ok", disk.judge_watching(nil, limit).level)
  local full = disk.judge_watching("ENOSPC", limit)
  assert(full.text:find("fs.inotify.max_user_watches=1048576", 1, true), full.text)
  assert(full.advice[1]:find("echo fs.inotify.max_user_watches=2097152 |", 1, true), full.advice[1])
  local other = disk.judge_watching("EACCES", limit)
  assert(other.level == "error" and vim.startswith(other.text, "Files cannot be watched: EACCES\n"), other.text)
end

tests["only a folder below the home folder is offered to be taken over"] = function()
  local folder = { name = "state", lost = "remembering" }
  helpers.equal("ok", disk.judge_folder(folder, "/home/ann/state", nil, "/home/ann").level)
  for blocked, taken_over in pairs({
    ["/home/ann/.local"] = true, ["/home/ann"] = false, ["/home/anna"] = false, ["/home"] = false, ["/"] = false,
  }) do
    local finding = disk.judge_folder(folder, blocked .. "/state", blocked, "/home/ann")
    helpers.equal("error", finding.level)
    assert(taken_over == (finding.advice:find("chown", 1, true) ~= nil), finding.advice)
    assert(finding.advice:find(blocked, 1, true), finding.advice)
  end
end

tests["every program of the Brewfile is on the page"] = function()
  local on_page = { [requirements.neovim.packages.brew] = true }
  for _, program in ipairs(vim.list_extend(vim.list_slice(requirements.programs), requirements.optional_programs)) do
    on_page[program.packages.brew] = true
  end
  local brewfile = vim.api.nvim_get_runtime_file("Brewfile", false)[1]
  for package in vim.fn.readblob(brewfile):gmatch('brew "([^"]+)"') do
    assert(on_page[package], package .. " is only in the Brewfile")
  end
end

local function install_fakes(folder, outputs)
  for name, output in pairs(outputs) do
    helpers.write(folder .. "/" .. name, { "#!/bin/sh", "echo '" .. output .. "'" })
    vim.fn.setfperm(folder .. "/" .. name, "rwxr-xr-x")
  end
end

tests["the page of a half finished installation"] = function()
  local home, page = vim.fn.tempname(), nil
  install_fakes(home .. "/bin", { git = "git version 2.43.0", fzf = "0.44.1 (debian)", bat = "bat 0.24.0" })
  vim.fn.mkdir(home .. "/state", "p")
  vim.fn.setfperm(home .. "/state", "r-xr-xr-x")
  with_environment({
    PATH = home .. "/bin", XDG_DATA_HOME = home .. "/data", XDG_STATE_HOME = home .. "/state", XDG_CACHE_HOME = home .. "/cache",
  }, function()
    vim.cmd("silent checkhealth pvim")
    page = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  end)
  vim.cmd("bwipeout!")
  for _, expected in ipairs({
    "OK git 2.43.0", "ERROR fzf 0.44.1 is too old, 0.59 or newer is needed", "ERROR ripgrep is missing",
    "OK bat 0.24.0", "WARNING prettier is missing\n  Does not work: formatting Markdown",
    "WARNING ast-grep is missing\n  Does not work: structural replace in files", "ERROR Missing plugins: flash.nvim",
    "ERROR Missing parsers: " .. table.concat(require("plugins.treesitter").opts.languages, ", "),
    "OK Own queries fit the installed parsers", "ERROR The state folder is not writable: " .. home,
    "OK The data folder is writable: " .. home, "OK Changes made by other programs are noticed",
  }) do
    assert(page:find(expected, 1, true), expected .. " is not in\n" .. page)
  end
end

return tests
