local update_runner = require("symbols.update_runner")
local languages = require("symbols.languages")
local manifests = require("symbols.store.manifest")
local picker = require("symbols.picker")
local project = require("project")
local rows = require("symbols.rows")
local search = require("symbols.store.search")

local api = vim.api
local M = {}

local quiet_start_ms = 1000

function M.find(name, opts)
  opts = opts or {}
  local root = opts.root or project.root()
  if not opts.only_reads then
    update_runner.check_later(root)
  end
  local definitions = {}
  for _, line in ipairs(search.find(manifests.directory(root), name)) do
    local definition = rows.parse(line)
    if definition then
      definition.language = languages.of_file(root .. "/" .. definition.path)
      table.insert(definitions, definition)
    end
  end
  return definitions
end

function M.status(root)
  return update_runner.status(root or project.root())
end

M.choose = picker.choose
M.picker = picker.open
M.fzf_source = picker.source

local function check_project()
  local root = project.root()
  if project.is_repository(root) then
    update_runner.check_later(root)
  end
end

function M.setup()
  local group = api.nvim_create_augroup("symbols", {})
  api.nvim_create_autocmd({ "VimEnter", "DirChanged" }, {
    group = group,
    callback = function()
      vim.defer_fn(check_project, quiet_start_ms)
    end,
  })
  api.nvim_create_autocmd({ "BufWritePost", "FocusGained" }, { group = group, callback = check_project })
  api.nvim_create_autocmd("User", { group = group, pattern = "DiskChanged", callback = check_project })
end

return M
