local api = vim.api
local M = {}
local wanted_rows, wanted_columns
local mouse_leads = false
local last_win, last_lnum

local mouse_keys = {}
for _, button in ipairs({ "Left", "Middle", "Right" }) do
  for _, action in ipairs({ "Mouse", "Drag", "Release" }) do
    mouse_keys[vim.keycode("<" .. button .. action .. ">")] = true
  end
end
local mouse_key_bytes = #vim.keycode("<LeftMouse>")

local function set_margin(rows, columns)
  if vim.go.scrolloff ~= rows then
    vim.go.scrolloff = rows
  end
  if vim.go.sidescrolloff ~= columns then
    vim.go.sidescrolloff = columns
  end
end

local function has_own_margin(win)
  return vim.wo[win][0].scrolloff ~= -1
end

local function free_rows(win, info)
  local lnum = api.nvim_win_get_cursor(win)[1]
  local first_row = vim.fn.screenpos(win, lnum, 1).row
  local height = api.nvim_win_text_height(win, { start_row = lnum - 1, end_row = lnum - 1 }).all
  local above = first_row - info.winrow - info.winbar
  local below = info.height - above - height
  local shows_start, shows_end = info.topline == 1, info.botline >= api.nvim_buf_line_count(info.bufnr)
  return math.min(shows_start and wanted_rows or above, shows_end and wanted_rows or below)
end

local function free_columns(win, info)
  if vim.wo[win].wrap then
    return wanted_columns
  end
  local lnum, col = unpack(api.nvim_win_get_cursor(win))
  local left = vim.fn.screenpos(win, lnum, col + 1).curscol - info.wincol - info.textoff
  local right = info.width - info.textoff - left - 1
  return math.min(info.leftcol == 0 and wanted_columns or left, right)
end

local function fitting_margin()
  local win = api.nvim_get_current_win()
  local info = vim.fn.getwininfo(win)[1]
  local rows, columns = free_rows(win, info), free_columns(win, info)
  return math.max(0, math.min(wanted_rows, rows)), math.max(0, math.min(wanted_columns, columns))
end

local function follow_cursor(args)
  local win, lnum = api.nvim_get_current_win(), vim.fn.line(".")
  local changed_line = win == last_win and lnum ~= last_lnum
  last_win, last_lnum = win, lnum
  if mouse_leads or has_own_margin(0) then
    return
  end
  local rows, columns = fitting_margin()
  local pushes_edge = changed_line and args.event == "CursorMoved" and rows == vim.go.scrolloff
  set_margin(pushes_edge and math.min(rows + 1, wanted_rows) or rows, columns)
end

local function keep_text_of_entered_window()
  if not has_own_margin(0) then
    local rows, columns = fitting_margin()
    set_margin(math.min(rows, vim.go.scrolloff), math.min(columns, vim.go.sidescrolloff))
  end
end

local function watch_mouse(key, typed)
  local pressed = typed ~= "" and typed or key
  mouse_leads = mouse_keys[pressed:sub(-mouse_key_bytes)] or false
  if mouse_leads then
    set_margin(0, 0)
  end
end

function M.release()
  mouse_leads = true
  set_margin(0, 0)
end

function M.setup()
  wanted_rows, wanted_columns = vim.go.scrolloff, vim.go.sidescrolloff
  local group = api.nvim_create_augroup("cursor_margin", {})
  api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, { group = group, callback = follow_cursor })
  api.nvim_create_autocmd("WinEnter", { group = group, callback = keep_text_of_entered_window })
  vim.on_key(watch_mouse, api.nvim_create_namespace("cursor_margin"))
end

return M
