local buffers = require("ui.search.everywhere.sources.buffers")
local commands = require("ui.search.everywhere.sources.commands")
local files = require("ui.search.everywhere.sources.files")
local outline = require("symbols.outline")
local outline_source = require("ui.search.everywhere.sources.outline")
local project_symbols = require("ui.search.everywhere.sources.project_symbols")
local recent = require("ui.search.everywhere.sources.recent")
local window = require("ui.search.everywhere.window")
local M = {}

local tracked_files = "git -c core.quotepath=off ls-files"

local function project_files(flags)
  local defaults = require("fzf-lua.config").globals.files
  return require("fzf-lua.providers.files").get_files_cmd(vim.tbl_extend("force", defaults, flags))
end

local function place(cwd)
  local buf = vim.api.nvim_get_current_buf()
  return {
    cwd = cwd or vim.fn.getcwd(), present_buf = buf, present = vim.api.nvim_buf_get_name(buf),
    previous_buf = vim.fn.bufnr("#"),
  }
end

local function open_all(options, here)
  local sources = {
    files.new(vim.tbl_extend("error", here, {
      command = options.command or project_files, has_fixed_files = options.command ~= nil,
    })),
    buffers.new(vim.tbl_extend("error", here, { prefix = "$" })),
  }
  if outline.is_available(here.present_buf) then
    table.insert(sources, outline_source.new(here))
  end
  table.insert(sources, project_symbols.new({
    root = options.cwd and vim.uv.fs_realpath(options.cwd),
    go_back = function()
      open_all(options, here)
    end,
  }))
  table.insert(sources, commands.new(here))
  window.open({ sources = sources, cwd = here.cwd, title = options.title or " Files " })
end

function M.open(options)
  options = options or {}
  open_all(options, place(options.cwd))
end

function M.open_config()
  M.open({ cwd = vim.fn.stdpath("config"), title = " Config Files " })
end

function M.open_tracked()
  M.open({ title = " Git Files ", command = function()
    return tracked_files
  end })
end

function M.open_recent()
  local here = place()
  window.open({ sources = { recent.new(here) }, cwd = here.cwd, title = " Recent Files " })
end

function M.open_buffers()
  local here = place()
  window.open({ sources = { buffers.new(here) }, cwd = here.cwd, title = " Buffers " })
end

return M
