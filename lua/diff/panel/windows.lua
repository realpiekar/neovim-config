local api = vim.api
local valid = require("diff.window").valid
local M = {}

local narrowest, widest_share = 36, 0.4

function M.even_sides(panel)
  api.nvim_win_call(valid(panel.right_win) and panel.right_win or panel.panel_win, function()
    vim.cmd("horizontal wincmd =")
  end)
end

local function set_width(panel, width)
  if width ~= api.nvim_win_get_width(panel.panel_win) then
    api.nvim_win_set_width(panel.panel_win, width)
    M.even_sides(panel)
  end
end

function M.fit(panel)
  if not panel.hidden then
    set_width(panel, math.min(math.max(panel.widest + 2, narrowest), math.floor(vim.o.columns * widest_share)))
  end
end

function M.hide(panel)
  if api.nvim_get_current_win() == panel.panel_win then
    vim.cmd("99wincmd l")
  end
  panel.hidden = true
  api.nvim_win_set_width(panel.panel_win, 0)
  M.even_sides(panel)
end

function M.reveal(panel)
  panel.hidden = false
  M.fit(panel)
end

function M.reveal_when_entered(panel)
  if not panel.hidden or not valid(panel.panel_win) then
    return
  elseif api.nvim_get_current_win() == panel.panel_win then
    M.reveal(panel)
  else
    set_width(panel, 0)
  end
end

local function on_start_screen()
  return vim.bo.filetype == "snacks_dashboard"
end

local function in_unused_window()
  return #api.nvim_list_tabpages() == 1 and vim.fn.winlayout()[1] == "leaf" and api.nvim_buf_get_name(0) == ""
    and (on_start_screen() or vim.bo.buftype == "" and not vim.bo.modified
      and api.nvim_buf_line_count(0) == 1 and vim.fn.getline(1) == "")
end

function M.open(panel)
  if not in_unused_window() then
    vim.cmd.tabnew()
  elseif on_start_screen() then
    vim.cmd.enew()
  end
  vim.bo.bufhidden = "wipe"
  panel.tab, panel.right_win = api.nvim_get_current_tabpage(), api.nvim_get_current_win()
  panel.shown = { index = 1, buf = api.nvim_get_current_buf() }
  panel.buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_name(panel.buf, ("change-list://%s//%d"):format(panel.origin.id, panel.tab))
  vim.bo[panel.buf].bufhidden = "wipe"
  panel.panel_win = api.nvim_open_win(panel.buf, true, { split = "left", win = -1, width = narrowest })
  for name, value in pairs({
    number = false, relativenumber = false, signcolumn = "no", foldcolumn = "0", foldmethod = "expr", foldminlines = 0,
    foldexpr = "get(b:change_list_folds, v:lnum - 1, 0)", foldtext = "b:change_list_foldtext[v:foldstart]",
    foldenable = true, wrap = true, linebreak = true, breakindent = true, spell = false, list = false,
    cursorline = true, winfixbuf = true, winfixwidth = true, fillchars = vim.go.fillchars .. ",eob: ",
  }) do
    vim.wo[panel.panel_win][0][name] = value
  end
end

return M
