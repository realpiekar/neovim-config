local api = vim.api
local code_diff = require("diff.algorithm")
local diff_window = require("diff.window")
local hunk_list = require("diff.hunks")
local paint = require("diff.unified.paint")
local registry = require("diff.registry")
local revision_buffer = require("diff.revision_buffer")
local M = {}
local views, watched, drawn = {}, {}, {}
local typing_delay = 100

local function lines_of(buf)
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  return #lines == 1 and lines[1] == "" and {} or lines
end

local function update(win)
  local view = M.view(win)
  if not view then
    return M.close(win)
  end
  view.stale, view.highlighter = nil, vim.treesitter.highlighter.active[view.base]
  view.moved = registry.moved_lines(api.nvim_win_get_tabpage(win))
  view.hunks = code_diff.hunks(lines_of(view.base), lines_of(view.buf), view.moved,
    vim.g.diff_ignore_whitespace or false)
  view.groups = hunk_list.merge(view.hunks)
  local scroll = api.nvim_win_call(win, vim.fn.winsaveview)
  paint.paint(view)
  paint.place_removed(view, 0, math.huge)
  diff_window.fold(win, vim.tbl_map(function(group)
    local first = math.max(group[3], 1)
    return { first, first + math.max(group[4], 1) - 1 }
  end, view.groups))
  api.nvim_win_call(win, function()
    vim.fn.winrestview({ topline = scroll.topline, topfill = scroll.topfill })
  end)
  M.reveal(win)
  if M.on_update then
    M.on_update(win)
  end
end

local function update_soon(view)
  local token = {}
  view.stale = token
  vim.defer_fn(function()
    if views[view.win] == view and view.stale == token then
      update(view.win)
    end
  end, diff_window.inserting() and typing_delay or 0)
end

local function watch(buf)
  if watched[buf] then
    return
  end
  watched[buf] = true
  local function changed()
    local used = false
    for _, view in pairs(views) do
      if view.buf == buf or view.base == buf then
        used = true
        view.captured = view.buf == buf and view.captured or {}
        update_soon(view)
      end
    end
    watched[buf] = used or nil
    return not used
  end
  api.nvim_buf_attach(buf, false, {
    on_lines = changed,
    on_reload = changed,
    on_detach = function()
      watched[buf] = nil
      vim.schedule(function()
        for win, view in pairs(views) do
          if view.buf == buf or view.base == buf then
            M.close(win)
          end
        end
      end)
    end,
  })
end

function M.view(win)
  local view = views[win]
  return view and api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == view.buf and view or nil
end

function M.show(win, base_buf)
  revision_buffer.retain(base_buf)
  M.close(win)
  local buf, ns = api.nvim_win_get_buf(win), diff_window.namespace("unified_diff", win)
  views[win] = { win = win, buf = buf, base = base_buf, ns = ns, captured = {} }
  watch(buf)
  watch(base_buf)
  local digits = #tostring(api.nvim_buf_line_count(base_buf))
  diff_window.style(win, { numberwidth = math.max(vim.go.numberwidth, digits + 1) })
  update(win)
end

function M.close(win)
  local view = views[win]
  if not view then
    return
  end
  views[win] = nil
  if api.nvim_buf_is_valid(view.buf) then
    api.nvim_buf_clear_namespace(view.buf, view.ns, 0, -1)
  end
  diff_window.unfold(win)
  if api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == view.buf then
    diff_window.unstyle(win)
  end
  revision_buffer.release(view.base)
end

function M.refresh(win)
  for _, shown in ipairs(win and { win } or vim.tbl_keys(views)) do
    if views[shown] then
      views[shown].captured = {}
    end
    update(shown)
  end
end

function M.reveal(win)
  local view = M.view(win)
  local first = view and view.removed[1]
  local on_top = first and hunk_list.first_line(first, 3) == 1
  if on_top and api.nvim_win_get_cursor(win)[1] == 1 and vim.fn.line("w0", win) == 1 then
    api.nvim_win_call(win, function()
      vim.fn.winrestview({ topfill = math.max(math.min(first[2], api.nvim_win_get_height(win) - 2), 0) })
    end)
  end
end

function M.next_change(forward)
  local win, last = api.nvim_get_current_win(), api.nvim_buf_line_count(0)
  local view = M.view(win)
  local lines = vim.tbl_map(function(group)
    local lnum = forward and group[3] or group[3] + math.max(group[4], 1) - 1
    return math.max(math.min(lnum, last), 1)
  end, view and view.groups or {})
  local target = hunk_list.next_line(lines, api.nvim_win_get_cursor(win)[1], forward, vim.v.count1)
  if target then
    diff_window.jump(target)
    vim.cmd("normal! ^")
    M.reveal(win)
  end
  return target ~= nil
end

api.nvim_set_decoration_provider(api.nvim_create_namespace("unified_diff"), {
  on_win = function(_, win, _, top, bottom)
    local view = views[win]
    if view and not view.stale then
      drawn[win] = view
      if M.view(win) then
        paint.place_removed(view, top, bottom + 1)
      end
    end
    return false
  end,
  on_end = function()
    for win, view in pairs(drawn) do
      drawn[win] = nil
      if not M.view(win) or view.highlighter ~= vim.treesitter.highlighter.active[view.base] then
        vim.schedule(function()
          M.refresh(win)
        end)
      elseif vim.fn.getwininfo(win)[1].textoff ~= view.textoff then
        api.nvim__redraw({ win = win, valid = false })
      end
    end
  end,
})

local group = api.nvim_create_augroup("unified_diff", {})
api.nvim_create_autocmd("WinClosed", {
  group = group,
  callback = function(args)
    M.close(tonumber(args.match))
  end,
})
api.nvim_create_autocmd({ "BufWinLeave", "BufWinEnter" }, {
  group = group,
  callback = function(args)
    local win = api.nvim_get_current_win()
    if views[win] and (views[win].buf == args.buf) == (args.event == "BufWinLeave") then
      M.close(win)
    end
  end,
})
api.nvim_create_autocmd({ "TextChanged", "InsertLeave" }, {
  group = group,
  callback = function(args)
    for win, view in pairs(views) do
      if view.stale and view.buf == args.buf then
        update(win)
      end
    end
  end,
})

return M
