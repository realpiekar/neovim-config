local disk = require("pvim.health.disk")
local languages = require("pvim.health.languages")
local packages = require("pvim.health.packages")
local plugins = require("pvim.health.plugins")
local programs = require("pvim.health.programs")
local requirements = require("pvim.health.requirements")
local terminal = require("pvim.health.terminal")
local M = {}

local function write(title, findings)
  vim.health.start(title)
  for _, finding in ipairs(findings) do
    vim.health[finding.level](finding.text, finding.advice)
  end
end

local function package_manager()
  return packages.manager(vim.fn.has("mac") == 1, function(command)
    return vim.fn.executable(command) == 1
  end)
end

local function judge_neovim(manager)
  local version = vim.version()
  local answer = { output = ("%d.%d.%d"):format(version.major, version.minor, version.patch) }
  return programs.judge(requirements.neovim, answer, manager)
end

function M.check()
  local manager = package_manager()
  local neovim = judge_neovim(manager)
  write("Neovim", { neovim })
  if neovim.level ~= "ok" then
    return
  end
  local root = vim.fs.dirname(vim.api.nvim_get_runtime_file("lazy-lock.json", false)[1])
  local finish_required = programs.start(requirements.programs, manager)
  local finish_optional = programs.start(requirements.optional_programs, manager)
  local finish_plugins = plugins.start(root, vim.fn.stdpath("data") .. "/lazy")
  local finish_languages = languages.start(root, require("plugins.treesitter").opts.languages)
  write("Required programs", finish_required())
  write("Optional programs", finish_optional())
  write("Plugins", finish_plugins())
  write("Languages", finish_languages())
  write("Terminal", terminal.check(manager))
  write("Files and folders", disk.check())
end

return M
