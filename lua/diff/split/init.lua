local api = vim.api
local diff_window = require("diff.window")
local hunk_list = require("diff.hunks")
local native_diff = require("diff.split.native_diff")
local transfer = require("diff.split.transfer")
local views = require("diff.split.views")
local M = {
  word_groups = require("diff.split.paint").word_groups,
  open = views.open,
  close = views.close,
  update = views.update,
  view = views.view,
  side = views.side,
  sync = views.sync,
  pin = views.pin,
}

function views.on_update(tab)
  if M.on_update then
    M.on_update(tab)
  end
end

function M.toggle_aligned()
  vim.g.diff_aligned = not vim.g.diff_aligned
  views.update_all()
  vim.notify("Diff aligned sides: " .. (vim.g.diff_aligned and "ON" or "OFF"))
end

local function fresh_side()
  local side, view = views.side(api.nvim_get_current_win())
  if view and view.stale then
    views.update(view.tab)
  end
  return side, view
end

function M.next_change(forward)
  local side, view = fresh_side()
  local last = vim.fn.line("$")
  local lines = vim.tbl_map(function(group)
    return math.min(group[side * 2 - 1], last)
  end, view and view.groups or {})
  local target = hunk_list.next_line(lines, vim.fn.line("."), forward, vim.v.count1)
  if target then
    diff_window.jump(target)
  end
  return target ~= nil
end

function M.first_change(forward)
  local side, view = fresh_side()
  local group = view and view.groups[forward and 1 or #view.groups]
  if group then
    diff_window.jump(group[side * 2 - 1])
    vim.cmd("normal! ^")
  end
end

local function copy(obtain, first, last)
  local side, view = fresh_side()
  if not view then
    return
  end
  local to = obtain and side or 3 - side
  local buf, total = view.sides[to].buf, vim.fn.line("$")
  if not vim.bo[buf].modifiable then
    vim.notify("Cannot make changes, 'modifiable' is off", vim.log.levels.WARN)
    return
  end
  local parts = first and transfer.parts_between(view.hunks, side, first, last or first, total)
    or { transfer.group_at(view.groups, side, vim.fn.line("."), total) }
  if #parts > 0 then
    transfer.replace(view, parts, to, obtain)
    views.update(view.tab)
    api.nvim_exec_autocmds("User", { pattern = "SplitDiffApplied", data = { buf = buf } })
  end
end

function M.obtain(first, last)
  copy(true, first, last)
end

function M.put(first, last)
  copy(false, first, last)
end

local function adopt_native(tab)
  if not api.nvim_tabpage_is_valid(tab) then
    return
  end
  local view, wins = views.view(tab), native_diff.windows(tab)
  local mixed = view and vim.iter(wins):any(function(win)
    return not vim.list_contains(view.wins, win)
  end)
  if mixed then
    views.close(view.wins[1])
    native_diff.switch(view.wins, "diffthis")
  elseif view and wins[1] then
    native_diff.switch(wins, "diffoff")
    views.update(tab)
  elseif #wins == 2 then
    views.open(unpack(native_diff.left_to_right(wins)))
  end
end

local adopt_native_soon, close_soon = vim.schedule_wrap(adopt_native), vim.schedule_wrap(views.close)

local group = api.nvim_create_augroup("split_diff", {})
api.nvim_create_autocmd({ "WinScrolled", "WinResized", "CursorMoved", "WinEnter" }, {
  group = group,
  callback = views.sync,
})
api.nvim_create_autocmd({ "InsertLeave", "TextChanged" }, {
  group = group,
  callback = views.update_stale,
})
api.nvim_create_autocmd("VimResized", {
  group = group,
  callback = function()
    views.update()
  end,
})
api.nvim_create_autocmd("WinClosed", {
  group = group,
  callback = function(args)
    local win = tonumber(args.match)
    views.close(win)
    if vim.wo[win].diff then
      adopt_native_soon(api.nvim_win_get_tabpage(win))
    end
  end,
})
api.nvim_create_autocmd({ "BufWinEnter", "BufEnter", "TabNewEntered" }, {
  group = group,
  callback = vim.schedule_wrap(views.close_broken),
})
api.nvim_create_autocmd("OptionSet", {
  group = group,
  pattern = "diff",
  callback = function()
    local win = api.nvim_get_current_win()
    if native_diff.switching then
      return
    elseif vim.v.option_new == false and views.side(win) then
      close_soon(win)
    else
      adopt_native_soon(api.nvim_get_current_tabpage())
    end
  end,
})
api.nvim_create_autocmd("VimEnter", {
  group = group,
  callback = function()
    local without_startup_options = "diffoff | setlocal wrap< foldmethod< foldlevel< foldenable< | diffthis"
    for _, tab in ipairs(api.nvim_list_tabpages()) do
      native_diff.switch(native_diff.windows(tab), without_startup_options)
      adopt_native(tab)
    end
  end,
})
api.nvim_create_autocmd("CmdlineLeave", {
  group = group,
  pattern = ":",
  callback = function()
    local view = views.view()
    local ok, command = pcall(api.nvim_parse_cmd, view and vim.fn.getcmdline() or "", {})
    if ok and command.cmd == "diffoff" and not vim.v.event.abort then
      close_soon(view.wins[1])
    end
  end,
})
api.nvim_create_autocmd("CmdlineLeavePre", {
  group = group,
  pattern = ":",
  callback = function()
    local side = views.side(api.nvim_get_current_win())
    local ok, command = pcall(api.nvim_parse_cmd, side and vim.fn.getcmdline() or "", {})
    local action = ok and ({ diffget = "obtain", diffput = "put" })[command.cmd]
    if action then
      vim.fn.setcmdline(("lua require('diff.split').%s(%s)"):format(action, table.concat(command.range or {}, ", ")))
    end
  end,
})
api.nvim_set_decoration_provider(api.nvim_create_namespace("split_diff"), {
  on_win = function(_, win)
    views.match_folds_soon(win)
    return false
  end,
})

return M
