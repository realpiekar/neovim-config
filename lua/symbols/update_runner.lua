local background_nvim = require("background_nvim")
local manifests = require("symbols.store.manifest")
local project_folder = require("project")
local M = {}

local builder = vim.api.nvim_get_runtime_file("scripts/symbols/update_index.lua", false)[1]
local settle_ms, shortest_rest_ms, longest_rest_ms, rest_per_work = 300, 500, 10 * 1000, 5
local projects = {}

local function project_at(root)
  projects[root] = projects[root] or {
    root = root,
    directory = manifests.directory(root),
    timer = assert(vim.uv.new_timer()),
    rest_until_ms = 0,
  }
  return projects[root]
end

local function announce(project)
  local manifest = manifests.read(project.directory)
  local rows_changed = manifest ~= project.manifest
  project.manifest = manifest
  vim.api.nvim_exec_autocmds("User", {
    pattern = "SymbolsChanged",
    modeline = false,
    data = { root = project.root, rows_changed = rows_changed },
  })
end

local function progress_reader(project)
  local rest = ""
  return vim.schedule_wrap(function(_, data)
    local lines = vim.split(rest .. (data or ""), "\n", { plain = true })
    rest = table.remove(lines)
    for _, line in ipairs(lines) do
      project.progress = vim.json.decode(line)
      announce(project)
    end
  end)
end

local function finish(project, result, started_ms)
  local worked_ms = vim.uv.now() - started_ms
  project.process, project.progress = nil, nil
  project.problem = result.code ~= 0 and vim.trim(result.stderr) or nil
  local rest_ms = math.min(math.max(shortest_rest_ms, worked_ms * rest_per_work), longest_rest_ms)
  project.rest_until_ms = vim.uv.now() + rest_ms
  announce(project)
  if project.asked_again then
    project.asked_again = false
    M.check_later(project.root)
  end
end

local function start(project)
  local command = background_nvim.command({
    "--clean", "--headless", "-l", builder, project.root, vim.o.runtimepath, project.directory,
  })
  local started_ms = vim.uv.now()
  local options = { stdin = true, text = true, stdout = progress_reader(project) }
  project.progress = {}
  project.manifest = manifests.read(project.directory)
  project.process = vim.system(command, options, vim.schedule_wrap(function(result)
    finish(project, result, started_ms)
  end))
end

function M.check(root)
  if project_folder.is_too_wide(root) then
    return
  end
  local project = project_at(root)
  if project.process then
    project.asked_again = true
  else
    project.timer:stop()
    start(project)
  end
end

function M.check_later(root)
  if project_folder.is_too_wide(root) then
    return
  end
  local project = project_at(root)
  if project.process then
    project.asked_again = true
  elseif not project.timer:is_active() then
    local delay_ms = math.max(settle_ms, project.rest_until_ms - vim.uv.now())
    project.timer:start(delay_ms, 0, vim.schedule_wrap(function()
      M.check(root)
    end))
  end
end

function M.status(root)
  local project = project_at(root)
  local manifest = manifests.read(project.directory)
  local progress = project.progress or {}
  return {
    root = root,
    indexing = project.process ~= nil,
    complete = manifest ~= nil and manifest.complete,
    parsed = progress.parsed,
    total = progress.total,
    files = manifest and manifest.file_count or 0,
    symbols = manifest and manifest.symbol_count or 0,
    problem = project.problem,
  }
end

return M
