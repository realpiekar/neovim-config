local api = vim.api
local window_options = require("window_options")
local M = {}

local plain_look = { signcolumn = "auto", foldcolumn = "auto:1", scrolloff = 0, sidescrolloff = 0 }

local function make_plain(win)
  local changed = {}
  for name, value in pairs(plain_look) do
    if vim.wo[win][0][name] == window_options.inherited_value(name) then
      vim.wo[win][0][name] = value
      changed[#changed + 1] = name
    end
  end
  vim.w[win].plain_options = vim.list_extend(changed, vim.w[win].plain_options or {})
end

local function make_usual(win)
  for _, name in ipairs(vim.w[win].plain_options) do
    vim.wo[win][0][name] = window_options.inherited_value(name)
  end
  vim.w[win].plain_options = nil
end

local function is_tool_window(win)
  return vim.bo.buftype ~= "" or api.nvim_win_get_config(win).relative ~= ""
end

local function fit_look()
  local win = api.nvim_get_current_win()
  if is_tool_window(win) then
    make_plain(win)
  elseif vim.w[win].plain_options then
    make_usual(win)
  end
end

function M.setup()
  local group = api.nvim_create_augroup("tool_windows", {})
  api.nvim_create_autocmd({ "BufWinEnter", "TermOpen", "CmdwinEnter" }, { group = group, callback = fit_look })
  api.nvim_create_autocmd("OptionSet", { group = group, pattern = "buftype", callback = fit_look })
end

return M
