local api = vim.api
local bar = require("diff.review.bar")
local jump = require("diff.review.jump")
local marks = require("diff.review.marks")
local moved = require("diff.review.moved")
local position = require("diff.review.position")
local registry = require("diff.registry")
local reviewed = require("diff.review.reviewed")
local ribbons = require("diff.review.ribbons")
local shown = require("diff.review.shown")
local split_diff = require("diff.split")
local strip = require("diff.review.strip")
local unified_diff = require("diff.unified")
local valid = require("diff.window").valid
local M = {}
local pending = {}

M.load_reviewed = reviewed.load
M.toggle_reviewed = reviewed.toggle
M.jump_moved = jump.to_other_end

local function bottom_lines(panel)
  return {
    vim.fn.line("w$", panel.right_win),
    valid(panel.left_win) and vim.fn.line("w$", panel.left_win),
  }
end

local function draw(tab)
  local panel = api.nvim_tabpage_is_valid(tab) and tab == api.nvim_get_current_tabpage() and registry.current_panel(tab)
  if not panel then
    return
  elseif not valid(panel.right_win) then
    return strip.close_all(panel)
  end
  local hunks = shown.hunks(panel)
  panel.review.bottoms = bottom_lines(panel)
  strip.close_stale(panel)
  ribbons.update(panel, hunks)
  bar.update(panel, hunks)
  position.update(panel, hunks)
end

function M.refresh(tab)
  tab = tab or api.nvim_get_current_tabpage()
  if pending[tab] or not registry.current_panel(tab) then
    return
  end
  pending[tab] = true
  vim.schedule(function()
    pending[tab] = nil
    draw(tab)
  end)
end

function M.decorate(panel)
  if api.nvim_tabpage_is_valid(panel.tab) then
    M.refresh(panel.tab)
    marks.paint(panel)
  end
end

function M.scan_moved(panel)
  moved.scan(panel, function(blocks)
    panel.moved = blocks
    local lines = registry.moved_lines(panel.tab)
    local unified, split = unified_diff.view(panel.right_win), shown.split_view(panel)
    if unified and not vim.deep_equal(unified.moved, lines) then
      unified_diff.refresh(panel.right_win)
    elseif split and not vim.deep_equal(split.moved, lines) then
      split_diff.update(panel.tab)
    end
    M.decorate(panel)
  end)
end

function M.track(panel)
  panel.review = { marks = {}, strips = {}, bottoms = {} }
  registry.add(panel)
end

function M.forget(panel)
  registry.remove(panel)
  if valid(panel.right_win) then
    vim.w[panel.right_win].review_position = nil
    if not split_diff.side(panel.right_win) then
      vim.wo[panel.right_win][0].winbar = ""
    end
  end
  marks.clear(panel)
  strip.close_all(panel)
end

split_diff.on_update = M.refresh
unified_diff.on_update = function(win)
  M.refresh(api.nvim_win_get_tabpage(win))
end

api.nvim_set_decoration_provider(api.nvim_create_namespace("review"), {
  on_end = function()
    local panel = registry.current_panel()
    if panel and valid(panel.right_win)
      and not vim.deep_equal(panel.review.bottoms, bottom_lines(panel)) then
      M.refresh()
    end
  end,
})

local group = api.nvim_create_augroup("review_bar", {})
api.nvim_create_autocmd("WinScrolled", {
  group = group,
  callback = function()
    draw(api.nvim_get_current_tabpage())
  end,
})
api.nvim_create_autocmd({ "CursorMoved", "WinResized", "WinEnter", "TabEnter" }, {
  group = group,
  callback = function()
    M.refresh()
  end,
})

return M
