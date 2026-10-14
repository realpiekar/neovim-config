local api = vim.api
local comparison_tab = require("diff.comparison_tab")
local registry = require("diff.registry")
local temporary_files = require("config.temporary_files")
local M = {}
local last_places, left_views, waiting = {}, {}, {}

local function is_remembered(buf)
  local file = api.nvim_buf_get_name(buf)
  return vim.bo[buf].buftype == "" and file ~= "" and not temporary_files.is_git_message(file)
end

local function shows_diff(win)
  local starts_as_diff = vim.v.vim_did_enter == 0 and vim.list_contains(vim.v.argv, "-d")
  return starts_as_diff or comparison_tab.is_compared(win) or registry.current_comparison() ~= nil
end

local function caller_wants_a_place()
  return vim.v.swapcommand ~= ""
end

local function read_last_place(buf)
  local lnum, col = unpack(api.nvim_buf_get_mark(buf, '"'))
  return lnum > 1 and lnum <= api.nvim_buf_line_count(buf) and { lnum, col } or nil
end

local function go_to(place)
  local last_col = math.max(#vim.fn.getline(place[1]) - 1, 0)
  api.nvim_win_set_cursor(0, { place[1], math.min(place[2], last_col) })
end

local function hide_rows_below_end()
  local height = vim.fn.winheight(0)
  local text = api.nvim_win_text_height(0, { start_row = vim.fn.line("w0") - 1, max_height = height })
  if text.all < height then
    vim.cmd("normal! " .. height - text.all .. vim.keycode("<C-y>"))
  end
end

local function show_first_screen_or_center()
  vim.fn.winrestview({ topline = 1 })
  if vim.fn.line("w0") > 1 then
    vim.cmd("normal! zz")
    hide_rows_below_end()
  end
end

local function show(win, place)
  local intact = api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == place.buf
  if not intact or shows_diff(win) or not vim.deep_equal(api.nvim_win_get_cursor(win), place.cursor) then
    return
  end
  api.nvim_win_call(win, function()
    vim.cmd("normal! zv")
    show_first_screen_or_center()
  end)
end

local function show_waiting()
  local places = waiting
  waiting = {}
  for win, place in pairs(places) do
    show(win, place)
  end
end

local function show_unless_caller_moves(buf)
  if next(waiting) == nil then
    api.nvim_create_autocmd("SafeState", { once = true, callback = show_waiting })
  end
  waiting[api.nvim_get_current_win()] = { buf = buf, cursor = api.nvim_win_get_cursor(0) }
end

local function on_read(args)
  last_places[args.buf] = read_last_place(args.buf)
end

local function on_shown(args)
  local buf = args.buf
  local place, view = last_places[buf], left_views[buf]
  last_places[buf], left_views[buf] = nil, nil
  if not is_remembered(buf) or shows_diff(0) then
    return
  elseif view then
    vim.fn.winrestview(view)
  elseif place and not caller_wants_a_place() then
    go_to(place)
    show_unless_caller_moves(buf)
  end
end

local function on_left(args)
  local buf = args.buf
  if not last_places[buf] and buf == api.nvim_get_current_buf() and is_remembered(buf) and not shows_diff(0) then
    left_views[buf] = vim.fn.winsaveview()
  end
end

local function on_wiped(args)
  last_places[args.buf], left_views[args.buf] = nil, nil
end

function M.setup()
  local group = api.nvim_create_augroup("last_places", {})
  api.nvim_create_autocmd("BufReadPost", { group = group, callback = on_read })
  api.nvim_create_autocmd("BufWinEnter", { group = group, callback = on_shown })
  api.nvim_create_autocmd({ "BufLeave", "BufUnload" }, { group = group, callback = on_left })
  api.nvim_create_autocmd("BufWipeout", { group = group, callback = on_wiped })
end

return M
