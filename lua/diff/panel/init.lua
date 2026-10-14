local api = vim.api
local comparison_tab = require("diff.comparison_tab")
local git_changes = require("git.changes")
local origins = require("diff.origin")
local registry = require("diff.registry")
local review = require("diff.review")
local events = require("diff.panel.events")
local keys = require("diff.panel.keys")
local list = require("diff.panel.list")
local navigation = require("diff.panel.navigation")
local queue = require("diff.panel.queue")
local windows = require("diff.panel.windows")
local M = { next_change = navigation.next_change }

local methods = {
  paint = list.paint, show_choice = list.show_choice, go_to = navigation.go_to, toggle_layout = navigation.toggle_layout,
  show_help = keys.show_help,
}

local function create(origin, request, listing, title, own_parts)
  local panel = setmetatable(vim.tbl_extend("error", {
    origin = origin, request = request, revision = request.revision, paths = request.paths,
    layout = comparison_tab.fitting_layout(), columns = vim.o.columns, hidden = false,
    current_file = 0, staging = {}, stale = false, busy = false, placing = false,
    scratch = {}, retained = {}, closed = false,
  }, own_parts or {}), { __index = methods })
  list.adopt(panel, listing)
  windows.open(panel)
  vim.b[panel.buf].tab_title = title
  review.track(panel)
  events.watch(panel)
  keys.set(panel)
  list.render(panel)
  api.nvim_win_set_cursor(panel.panel_win, {
    panel.file_lnums[1] or panel.commit and 1 or panel.header_lines + 1, 0,
  })
  vim.bo[panel.buf].filetype = "change-list"
  vim.cmd.redrawtabline()
  return panel
end

local function show_first(panel, file)
  local first = panel.nodes[file] or panel.rows[panel.file_lnums[1]]
  if first then
    api.nvim_win_set_cursor(panel.panel_win, { first.lnum, 0 })
    queue.show_now(panel, { path = first.path, focus = true })
  end
end

local function current_folder()
  local name = api.nvim_buf_get_name(0)
  return vim.b.repo_root or vim.bo.buftype == "" and name ~= "" and vim.fs.dirname(name) or vim.fn.getcwd()
end

function M.open(request, opts, done)
  opts = opts or {}
  local win, dir = api.nvim_get_current_win(), opts.folder or current_folder()
  request = vim.tbl_extend("keep", request, { cwd = vim.fn.getcwd() })
  git_changes.start(function()
    local panel
    local ok, problem = pcall(function()
      local repo, problem = git_changes.repo(dir)
      if not repo then
        error(problem, 0)
      end
      local listing = git_changes.list(repo, request)
      if api.nvim_get_current_win() ~= win then
        return
      end
      panel = create(origins.from_git(repo), request, listing, opts.title)
      show_first(panel, opts.first_file)
    end)
    if not ok then
      vim.notify(problem, vim.log.levels.ERROR)
    end
    if done then
      done(panel and panel.buf)
    end
  end)
end

function M.open_texts(texts)
  local origin = origins.from_texts(texts.folder, texts.name, texts.read)
  local listing = { base = "before", target = "after", entries = vim.list_slice(texts.entries) }
  git_changes.sort_for_tree(listing.entries)
  local panel = create(origin, { revision = texts.title }, listing, texts.title, {
    names = texts.names, header = texts.header, footer = texts.footer, keys = texts.keys, on_side_opened = texts.on_side_opened,
  })
  show_first(panel)
  return panel
end

function M.find()
  return (registry.current_panel() or {}).buf
end

function M.toggle()
  local panel = registry.current_panel()
  if not panel then
    vim.notify("No diff panel in this tab", vim.log.levels.WARN)
  elseif panel.hidden then
    windows.reveal(panel)
  else
    windows.hide(panel)
  end
end

function M.changed(root)
  for _, panel in ipairs(registry.panels()) do
    if not panel.target and panel.origin.folder == root then
      queue.refresh(panel)
    end
  end
end

function M.next_file(offset, wrap)
  local panel = registry.current_panel()
  if panel then
    navigation.move(panel, offset, wrap)
  end
  return panel ~= nil
end

keys.set_global()
events.watch_editor()

return M
