local api = vim.api
local shells = require("ui.terminal.shells")
local M = { winbar = "" }

function M.main_window(skip)
  local wins = { api.nvim_get_current_win(), vim.fn.win_getid(vim.fn.winnr("#")), unpack(api.nvim_tabpage_list_wins(0)) }
  return vim.iter(wins):find(function(win)
    if win == 0 or win == skip or not api.nvim_win_is_valid(win) or api.nvim_win_get_config(win).relative ~= "" then
      return false
    end
    local buf = api.nvim_win_get_buf(win)
    return vim.bo[buf].buftype == "" or vim.bo[buf].filetype == "snacks_dashboard" or vim.b[buf].snacks_main == true
  end)
end

local function window_options(win)
  local options, not_carried = {}, { scroll = true, scrolloff = true, sidescrolloff = true }
  for name, info in pairs(api.nvim_get_all_options_info()) do
    if info.scope == "win" and not not_carried[name] then
      options[name] = vim.wo[win][name]
    end
  end
  return options
end

local function carry_over(loaded, own)
  for name, value in pairs(loaded) do
    if value ~= own[name] then
      vim.wo[0][0][name] = value
    else
      vim.cmd("setlocal " .. name .. "<")
    end
  end
end

local function enter_with(buf, target)
  if target then
    local ignored = vim.o.eventignore
    if vim.fn.isdirectory(api.nvim_buf_get_name(buf)) == 1 then
      vim.opt.eventignore:append({ "BufEnter", "BufWinEnter" })
    end
    api.nvim_win_set_buf(target, buf)
    api.nvim_set_current_win(target)
    vim.o.eventignore = ignored
  else
    api.nvim_set_current_win(vim.iter(api.nvim_tabpage_list_wins(0)):find(function(win)
      return api.nvim_win_get_config(win).relative == ""
    end))
    vim.cmd("sbuffer " .. buf)
  end
end

function M.move_out(term, shell)
  if not term:win_valid() then
    return true
  end
  local win = term.win
  local buf = api.nvim_win_get_buf(win)
  if buf == shell or not api.nvim_buf_is_valid(shell) or not term:on_current_tab() then
    return
  end
  local loaded = window_options(win)
  local target = M.main_window(win)
  api.nvim_win_set_buf(win, shell)
  local own = window_options(win)
  enter_with(buf, target)
  carry_over(loaded, own)
  vim.cmd.stopinsert()
end

local function tabline_height()
  local mode = vim.o.showtabline
  return (mode == 2 or mode == 1 and #api.nvim_list_tabpages() > 1) and 1 or 0
end

function M.open(id)
  local term = Snacks.terminal.open(nil, {
    count = id,
    auto_close = false,
    win = {
      position = "float",
      border = "none",
      width = 0,
      height = function()
        return vim.o.lines - vim.o.cmdheight - 1 - tabline_height()
      end,
      row = tabline_height,
      col = 0,
      backdrop = false,
      wo = {
        winbar = M.winbar,
        winhighlight = "Normal:Normal,NormalNC:Normal,NormalFloat:Normal",
      },
    },
  })
  local shell = term.buf
  shells.register(shell, id)
  term.fixbuf = function(self)
    return M.move_out(self, shell)
  end
end

return M
