local background_nvim = require("background_nvim")
local update_runner = require("symbols.update_runner")
local preview = require("symbols.picker.preview")
local project = require("project")
local query = require("symbols.picker.query")
local result_list = require("result_list")
local rows = require("symbols.rows")
local manifests = require("symbols.store.manifest")

local M = {}

local printer = vim.api.nvim_get_runtime_file("scripts/symbols/print_rows.lua", false)[1]
local event_group = vim.api.nvim_create_augroup("symbols_picker", {})

local function contents(root, only_types)
  local status = update_runner.status(root)
  local command = background_nvim.command({
    "--clean", "--headless", "-l", printer, manifests.directory(root),
    only_types and "types" or "all", status.complete and "once" or "follow",
  })
  return table.concat(vim.tbl_map(vim.fn.shellescape, command), " ")
end

local function title(root, only_types)
  local name = only_types and "Project Types" or "Project Symbols"
  local status = update_runner.status(root)
  if status.problem then
    return (" %s, indexing failed: %s "):format(name, vim.split(status.problem, "\n")[1])
  elseif status.indexing and status.total then
    return (" %s, indexing %d of %d files "):format(name, status.parsed, status.total)
  end
  return (" %s "):format(name)
end

local function shown_window(root)
  local window = require("fzf-lua.utils").fzf_winobj()
  return window and window._o.symbols_root == root and window or nil
end

local function reload_unless_moved(window, root, only_types)
  local reload = "reload-sync:" .. contents(root, only_types)
  local when_on_top = '[ "${FZF_POS:-1}" -gt 1 ] || echo ' .. vim.fn.shellescape(reload)
  require("fzf-lua.win").on_SIGWINCH(window._o, "symbols", function()
    return "transform:" .. when_on_top
  end)
  window:SIGWINCH({ "symbols" })
end

local function follow_index(root, only_types)
  vim.api.nvim_create_autocmd("User", {
    group = event_group,
    pattern = "SymbolsChanged",
    callback = function(event)
      local window = shown_window(root)
      if not window or event.data.root ~= root then
        return
      end
      window:update_main_title(title(root, only_types))
      if event.data.rows_changed and update_runner.status(root).complete then
        reload_unless_moved(window, root, only_types)
      end
    end,
  })
end

function M.source(opts)
  opts = opts or {}
  local root = opts.root or project.root()
  update_runner.check(root)
  return {
    contents = contents(root, opts.only_types),
    opts = {
      cwd = root,
      symbols_root = root,
      previewer = preview.spec(),
      actions = vim.deepcopy(require("fzf-lua.config").globals.actions.files),
      winopts = { title = title(root, opts.only_types) },
      fzf_opts = query.fields(),
      fzf_cli_args = query.binding(),
      _fmt = { from = preview.place },
    },
  }
end

function M.open(opts)
  opts = opts or {}
  local root = opts.root or project.root()
  if project.is_too_wide(root) then
    vim.notify("Open a project folder to search its symbols", vim.log.levels.WARN)
    return
  end
  local source = M.source({ root = root, only_types = opts.only_types })
  source.opts.query = opts.query
  source.opts.actions["ctrl-g"] = {
    fn = function()
      M.open({ root = root, only_types = not opts.only_types, query = require("fzf-lua").get_last_query() })
    end,
    header = opts.only_types and "All Symbols" or "Types Only",
    desc = "toggle-types",
  }
  source.opts.actions["ctrl-q"] = result_list.keep_action("Project Symbols")
  vim.api.nvim_clear_autocmds({ group = event_group })
  follow_index(root, opts.only_types)
  require("fzf-lua").fzf_exec(source.contents, source.opts)
end

function M.choose(definitions, opts)
  local lines = vim.tbl_map(function(definition)
    return rows.format(definition, definition.path)
  end, definitions)
  require("fzf-lua").fzf_exec(lines, {
    cwd = opts.root,
    previewer = preview.spec(),
    actions = vim.tbl_extend("force", require("fzf-lua.config").globals.actions.files, {
      ["ctrl-q"] = result_list.keep_action(opts.title),
    }, opts.actions or {}),
    winopts = { title = " " .. opts.title .. " " },
    fzf_opts = query.fields(),
    fzf_cli_args = query.binding(),
    _fmt = { from = preview.place },
  })
end

return M
