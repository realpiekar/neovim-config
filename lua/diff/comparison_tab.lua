local api = vim.api
local diff_window = require("diff.window")
local registry = require("diff.registry")
local split_diff = require("diff.split")
local unified_diff = require("diff.unified")
local M = {}

local columns_for_split = 160
local position_variable = "review_position"

function M.shows_diff(win)
  return unified_diff.view(win) ~= nil or split_diff.side(win) ~= nil
end

function M.is_compared(win)
  return vim.wo[win].diff or M.shows_diff(win)
end

function M.fitting_layout()
  return vim.o.columns >= columns_for_split and "split" or "unified"
end

function M.toggle_layout()
  local comparison = registry.current_comparison()
  if comparison then
    comparison:toggle_layout()
  else
    vim.notify("No diff panel in this tab", vim.log.levels.WARN)
  end
end

function M.set_title(win, label, path)
  local function escaped(text)
    return (text:gsub("%%", "%%%%"))
  end
  vim.wo[win][0].winbar = (" %s  %%<%s%%= %%{get(w:, '%s', '')} "):format(
    escaped(label), escaped(vim.fn.strtrans(path)), position_variable)
end

function M.clear_title(win)
  vim.wo[win][0].winbar = ""
end

local clear_leftover_titles = vim.schedule_wrap(function()
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    local has_title = vim.wo[win].winbar:find(position_variable, 1, true)
    if has_title and not registry.comparison_at(win) and not split_diff.side(win) then
      M.clear_title(win)
    end
  end
end)

function M.land_on_change(forward)
  local win = api.nvim_get_current_win()
  local view = unified_diff.view(win)
  if not view then
    split_diff.first_change(forward)
    return split_diff.side(win) ~= nil
  end
  local group = view.groups[forward and 1 or #view.groups]
  if group then
    diff_window.jump(math.max(group[3], 1))
    vim.cmd("normal! ^")
    unified_diff.reveal(win)
  end
  return group ~= nil
end

function M.close()
  if #api.nvim_list_tabpages() == 1 then
    vim.cmd("tabnew | tabprevious")
  end
  vim.cmd.tabclose()
end

api.nvim_create_autocmd({ "WinNew", "BufWinEnter", "TabNewEntered", "WinClosed" }, {
  group = api.nvim_create_augroup("comparison_tab", {}),
  callback = clear_leftover_titles,
})

return M
