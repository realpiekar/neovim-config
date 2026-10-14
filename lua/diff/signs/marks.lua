local api = vim.api
local comparison = require("diff.signs.comparison")
local M = {}
local namespace = api.nvim_create_namespace("change_signs")
local signs = {}
for name, prefix in pairs({ unstaged = "Change", staged = "ChangeStaged" }) do
  signs[name] = {
    add = { text = "┃", group = prefix .. "Add" },
    change = { text = "┃", group = prefix .. "Modify" },
    delete = { text = "▁", group = prefix .. "Delete" },
    topdelete = { text = "▔", group = prefix .. "Delete" },
    changedelete = { text = "~", group = prefix .. "Modify" },
  }
end

local function set_sign(buf, first, last, text, group, id)
  api.nvim_buf_set_extmark(buf, namespace, first, 0, {
    id = id, end_row = last, end_col = 0, end_right_gravity = true, invalidate = true,
    sign_text = text, sign_hl_group = group, priority = 6,
  })
end

local function signs_by_line(state)
  local shown = {}
  for lnum, kind in pairs(state.unstaged.kinds) do
    shown[lnum] = signs.unstaged[kind]
  end
  local to_buffer = comparison.translator(state.unstaged.groups, comparison.old_side, comparison.new_side)
  for lnum = 1, math.max(#state.index.lines, 1) do
    local kind = state.staged.kinds[lnum]
    local row = kind and to_buffer(lnum)
    if row then
      shown[row] = shown[row] or signs.staged[kind]
    end
  end
  return shown
end

function M.clear(buf)
  api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
end

function M.place(state)
  local shown = signs_by_line(state)
  M.clear(state.buf)
  local lnum = 1
  while lnum <= math.max(#state.buffer.lines, 1) do
    local first, sign = lnum, shown[lnum]
    if sign then
      while shown[lnum + 1] == sign do
        lnum = lnum + 1
      end
      set_sign(state.buf, first - 1, lnum - 1, sign.text, sign.group)
    end
    lnum = lnum + 1
  end
end

function M.keep_edited(buf, first, last)
  local marks = api.nvim_buf_get_extmarks(buf, namespace, { first, 0 }, { last, -1 }, { details = true })
  for _, mark in ipairs(marks) do
    if mark[4].invalid then
      set_sign(buf, mark[2], mark[2], mark[4].sign_text, mark[4].sign_hl_group, mark[1])
    end
  end
end

function M.sign_at(pos)
  if pos.winid == 0 or pos.line == 0 or pos.wincol > vim.fn.getwininfo(pos.winid)[1].textoff then
    return false
  end
  local text, row = vim.fn.screenstring(pos.screenrow, pos.screencol), pos.line - 1
  local marks = api.nvim_buf_get_extmarks(api.nvim_win_get_buf(pos.winid), namespace, { row, 0 }, { row, -1 }, {
    details = true, overlap = true,
  })
  return vim.iter(marks):any(function(mark)
    return not mark[4].invalid and vim.trim(mark[4].sign_text) == text
  end)
end

return M
