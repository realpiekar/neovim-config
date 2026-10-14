local api = vim.api
local keys = require("popup.keys")
local M = {}

local leaving_keys = { start = { "<Left>", "<Home>" }, stop = { "<Right>" }, line_end = { "<End>" } }
local keys_out_of_select_mode = { "<C-g>", "<C-v>", "<C-q>" }
local deleting_keys = { "<BS>", "<Del>", "<C-h>", "<C-w>", "<C-u>" }

function M.file_name(path)
  local folder, name = path:match("^(.-)([^/]*)/?$")
  local without_extension = name:match("^(.+)%.[^.]*$") or name
  return { first = #folder, last = #folder + #without_extension }
end

function M.type_at(field, column)
  vim.cmd("normal! \27")
  vim.cmd.startinsert()
  api.nvim_win_set_cursor(field.win, { 1, column })
end

local function select_now(field, range)
  if not api.nvim_win_is_valid(field.win) then
    return
  end
  api.nvim_win_set_cursor(field.win, { 1, range.first })
  vim.cmd("normal! v")
  api.nvim_win_set_cursor(field.win, { 1, range.last })
  local select_mode, black_hole_register = "\7", "\18_"
  vim.cmd("normal! " .. select_mode .. black_hole_register)
end

function M.select(field, range)
  if api.nvim_get_mode().mode == "n" then
    return select_now(field, range)
  end
  vim.cmd.stopinsert()
  vim.schedule(function()
    select_now(field, range)
  end)
end

function M.bind(field, range)
  local columns = { start = range.first, stop = range.last, line_end = vim.v.maxcol }
  for place, place_keys in pairs(leaving_keys) do
    keys.bind(field.buf, "s", place_keys, function()
      M.type_at(field, columns[place])
    end)
  end
  keys.ignore(field.buf, "s", keys_out_of_select_mode)
  keys.bind(field.buf, "s", deleting_keys, function()
    api.nvim_buf_set_text(field.buf, 0, range.first, 0, range.last, {})
    M.type_at(field, range.first)
  end)
end

return M
