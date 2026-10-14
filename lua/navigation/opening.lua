local comparison_tab = require("diff.comparison_tab")
local registry = require("diff.registry")

local api = vim.api
local M = {}

local farthest_shift = 200

local function shows_name(buf, place, row)
  local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
  return line:sub(place.column + 1, place.column + #place.name) == place.name
end

local function moved_row(buf, place)
  for shift = 0, farthest_shift do
    for _, row in ipairs({ place.row - shift, place.row + shift }) do
      if row >= 0 and shows_name(buf, place, row) then
        return row
      end
    end
  end
  return place.row
end

local function row_of(buf, place)
  local row = place.name and moved_row(buf, place) or place.row
  return math.min(row, api.nvim_buf_line_count(buf) - 1)
end

function M.needs_tab()
  local win = api.nvim_get_current_win()
  return registry.current_comparison() ~= nil or comparison_tab.shows_diff(win)
end

function M.list_actions()
  return {
    enter = {
      fn = function(selected, opts)
        local actions = require("fzf-lua.actions")
        local open = M.needs_tab() and not selected[2] and actions.file_tabedit or actions.file_edit_or_qf
        open(selected, opts)
      end,
      desc = "file-edit-or-qf",
    },
  }
end

function M.open(origin, place)
  if place.is_here or place.path == origin.path and not origin.is_revision then
    vim.cmd("normal! m'")
  else
    local file = vim.fn.fnamemodify(vim.fs.joinpath(origin.root, place.path), ":.")
    vim.cmd[M.needs_tab() and "tabedit" or "edit"](vim.fn.fnameescape(file))
  end
  api.nvim_win_set_cursor(0, { row_of(0, place) + 1, place.column })
  vim.cmd("normal! zv")
end

return M
