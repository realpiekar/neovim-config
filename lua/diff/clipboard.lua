local api = vim.api
local comparison_tab = require("diff.comparison_tab")
local registry = require("diff.registry")
local revision_buffer = require("diff.revision_buffer")
local split_diff = require("diff.split")
local unified_diff = require("diff.unified")
local valid = require("diff.window").valid
local M = {}

local function buffer_lines(lines)
  return vim.tbl_map(function(line)
    return (line:gsub("\r$", ""):gsub("\n", "\0"))
  end, lines)
end

local function read_only_copy(source, lines)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  local options = vim.bo[buf]
  options.bufhidden, options.undolevels, options.modifiable = "wipe", -1, false
  if vim.bo[source].buftype == "" or revision_buffer.parse(api.nvim_buf_get_name(source)) then
    options.filetype = vim.bo[source].filetype
    options.tabstop = vim.bo[source].tabstop
  end
  return buf
end

local function label_and_path(source, selection)
  local name = api.nvim_buf_get_name(source)
  local side = revision_buffer.parse(name)
  local path = side and side.path or name == "" and "Untitled" or vim.fn.fnamemodify(name, ":~:.")
  if not selection then
    return side and side.revision:sub(1, 8) or "Editor", path
  end
  local last = selection.last > selection.first and "-" .. selection.last or ""
  return "Selection", path .. ":" .. selection.first .. last
end

local function show(view, layout)
  local win, left_win = view.right_win, view.left_win
  view.left_win = nil
  split_diff.close(win)
  unified_diff.close(win)
  if left_win then
    api.nvim_set_current_win(win)
    api.nvim_win_close(left_win, false)
  end
  if layout == "unified" then
    comparison_tab.set_title(win, "Clipboard → " .. view.label, view.path)
    unified_diff.show(win, view.clipboard_buf)
  else
    view.left_win = api.nvim_open_win(view.clipboard_buf, false, { split = "left", win = win })
    comparison_tab.set_title(view.left_win, "Clipboard", "")
    comparison_tab.set_title(win, view.label, view.path)
    split_diff.open(view.left_win, win)
  end
end

local function toggle_layout(view)
  show(view, view.left_win and "unified" or "split")
end

local function intact(view)
  local function shows(win, buf)
    return valid(win) and api.nvim_win_get_tabpage(win) == view.tab and api.nvim_win_get_buf(win) == buf
  end
  return shows(view.right_win, view.compared_buf) and (not view.left_win or shows(view.left_win, view.clipboard_buf))
end

local function clear_titles(view)
  for _, win in pairs({ view.left_win, view.right_win }) do
    if valid(win) then
      comparison_tab.clear_title(win)
    end
  end
end

local function finish(view)
  registry.remove_panelless(view)
  split_diff.close(view.right_win)
  unified_diff.close(view.right_win)
  clear_titles(view)
  if api.nvim_tabpage_is_valid(view.tab) then
    vim.t[view.tab].tab_title = nil
  end
  revision_buffer.release(view.clipboard_buf)
end

local function watch(view)
  local group = api.nvim_create_augroup("clipboard_diff_" .. view.tab, {})
  api.nvim_create_autocmd("WinClosed", {
    group = group,
    callback = function(args)
      if registry.is_side(view, tonumber(args.match)) then
        clear_titles(view)
      end
    end,
  })
  api.nvim_create_autocmd({ "WinClosed", "BufWinEnter", "TabNewEntered" }, {
    group = group,
    callback = vim.schedule_wrap(function()
      local finished = registry.current_comparison(view.tab) ~= view
      if not finished and not intact(view) then
        api.nvim_del_augroup_by_id(group)
        finish(view)
      end
    end),
  })
end

local function open(source, selection, clipboard, text)
  local label, path = label_and_path(source, selection)
  local editable = not selection and vim.bo[source].buftype == ""
  local compared_buf = editable and source or read_only_copy(source, text)
  vim.cmd("tab sbuffer " .. compared_buf)
  local view = {
    tab = api.nvim_get_current_tabpage(), right_win = api.nvim_get_current_win(), toggle_layout = toggle_layout,
    clipboard_buf = read_only_copy(source, clipboard), compared_buf = compared_buf, label = label, path = path,
  }
  registry.add_panelless(view)
  watch(view)
  revision_buffer.retain(view.clipboard_buf, true, false)
  vim.t.tab_title = "Clipboard vs " .. vim.fs.basename(path)
  show(view, comparison_tab.fitting_layout())
  comparison_tab.land_on_change(true)
  vim.cmd("normal! zz")
  split_diff.sync()
end

function M.compare(source, selection)
  local clipboard = buffer_lines(vim.fn.getreg("+", 1, true))
  local text = selection and buffer_lines(selection.lines) or api.nvim_buf_get_lines(source, 0, -1, false)
  if table.concat(clipboard) == "" then
    vim.notify("The clipboard is empty", vim.log.levels.WARN)
  elseif vim.deep_equal(clipboard, text) then
    vim.notify("The clipboard is the same as the " .. (selection and "selection" or "file"))
  else
    open(source, selection, clipboard, text)
  end
end

return M
