local api = vim.api
local clamp = require("popup.layout").clamp
local log_view = require("git.window.log_view")
local panes = require("git.window.panes")
local shown = require("git.window.shown")
local view = require("git.window.view")
local M = {}

function M.plan(columns, lines, wanted)
  local place = columns >= 140 and "right" or lines >= 30 and "below" or nil
  if wanted.details == false then
    place = nil
  elseif wanted.details then
    place = place or "below"
  end
  local with_tree = wanted.tree
  if with_tree == nil then
    with_tree = columns >= 100
  end
  return { tree = with_tree, details = place }
end

local function plan_now(window)
  local wanted = window.wanted
  if wanted.details == nil and panes.current(window) == window.editor then
    wanted = { tree = wanted.tree, details = true }
  end
  return M.plan(vim.o.columns, vim.o.lines, wanted)
end

function M.want(window, name, visible)
  window.wanted[name] = nil
  local visible_anyway = plan_now(window)[name] and true or false
  if visible_anyway ~= visible then
    window.wanted[name] = visible
  end
end

function M.fit(window)
  if window.banner:visible() then
    view.render_banner(window)
  end
  view.render_tree(window)
  view.render_details(window)
  view.render_bars(window)
  log_view.refit(window)
end

local function place_tree(window)
  if not window.shape.tree then
    window.tree:close()
  else
    window.tree:open({ split = "left", win = -1, width = clamp(math.floor(vim.o.columns * 0.2), 30, 46) })
  end
end

local function close_details(window)
  window.info:close()
  window.editor:close()
  window.files:close()
end

local function place_details(window)
  local columns, lines = vim.o.columns, vim.o.lines
  local lower = window.editor:visible() and window.editor or window.info
  if window.shape.details == "right" then
    window.files:open_or_move({ split = "right", win = -1, width = clamp(math.floor(columns * 0.24), 38, 56) })
    lower:open_or_move({ split = "below", win = window.files.win, height = math.floor(lines * 0.45) })
  else
    window.files:open_or_move({ split = "below", win = window.log.win, height = clamp(math.floor(lines * 0.35), 7, 18) })
    lower:open_or_move({ split = "right", win = window.files.win, width = math.floor(window.files:width() / 2) })
  end
end

function M.arrange(window)
  local before = window.shape.details
  local row, top = window.log:view()
  window.shape = plan_now(window)
  if not window.shape.details then
    close_details(window)
  end
  place_tree(window)
  if window.shape.details and (window.shape.details ~= before or not window.files:visible()) then
    place_details(window)
  end
  if window.shape.details == "below" then
    api.nvim_win_set_width(window.files.win, math.floor(window.log:width() / 2))
  end
  shown.choose_pane(window)
  panes.fix_sizes(window)
  window.log:place(row, top)
  panes.mark_active(window)
  M.fit(window)
end

function M.toggle_pane(window, name)
  local pane = name == "tree" and window.tree or window.files
  M.want(window, name, not pane:visible())
  if pane:visible() and api.nvim_get_current_win() ~= window.log.win then
    api.nvim_set_current_win(window.log.win)
  end
  M.arrange(window)
end

return M
