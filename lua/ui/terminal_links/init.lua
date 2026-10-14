local api = vim.api
local terminal = require("ui.terminal")
local shells = require("ui.terminal.shells")
local parse = require("ui.terminal_links.parse")
local files = require("ui.terminal_links.files")
local M = {}

local function text_under(win, lnum, col)
  local info = vim.fn.getwininfo(win)[1]
  local first = math.max(lnum - 5, 1)
  local rows = api.nvim_buf_get_lines(info.bufnr, first - 1, lnum + 5, false)
  local clicked = lnum - first + 1
  return rows[clicked] or "", parse.join_wrapped(rows, clicked, col, info.width - info.textoff)
end

local function links_under(row, col, text, text_col)
  local links = parse.links_at(text, text_col)
  if #links == 0 then
    return
  end
  local name = links[#links].name
  if text ~= row then
    vim.list_extend(links, parse.links_at(row, col))
  end
  vim.list.unique(links, function(link)
    return link.path .. ":" .. (link.line or "")
  end)
  return links, name, parse.is_separator(row, col)
end

local function leave_terminal_mode(action)
  if vim.fn.mode() ~= "t" then
    return action()
  end
  api.nvim_create_autocmd("TermLeave", { once = true, callback = vim.schedule_wrap(action) })
  vim.cmd.stopinsert()
end

local function choose(found, at, open)
  vim.ui.select(found.files, {
    prompt = found.link.name, kind = "file", at = at,
    format_item = function(file)
      return vim.fs.relpath(found.root, file) or file
    end,
  }, function(file)
    if file then
      open(file)
    end
  end)
end

local function hide_terminal(buf)
  for _, term in ipairs(shells.list_with_programs()) do
    if term.buf == buf and term:win_valid() and term:is_floating() then
      term:hide()
    end
  end
end

local function open_file(file, link, target, source)
  if target and api.nvim_win_is_valid(target) then
    api.nvim_set_current_win(target)
  else
    if api.nvim_win_is_valid(source) then
      api.nvim_set_current_win(source)
    end
    vim.cmd("aboveleft new")
  end
  vim.cmd.edit(vim.fn.fnameescape(file))
  if link.line then
    vim.fn.cursor(math.max(link.line, 1), math.max(link.col or 1, 1))
    vim.cmd("normal! zz")
  end
end

local function open_address(address)
  local _, problem = vim.ui.open(address)
  if problem then
    Snacks.notifier.notify(problem, "warn", { title = "Terminal" })
  end
end

local function follow(win, lnum, col, at)
  local buf = api.nvim_win_get_buf(win)
  local row, text, text_col = text_under(win, lnum, col)
  local address = parse.address_at(text, text_col)
  if address then
    return open_address(address)
  end
  local links, name, on_separator = links_under(row, col, text, text_col)
  if not links then
    return
  end
  local info = vim.b[buf].snacks_terminal
  local target = terminal.main_window()
  local found = files.find(links, buf, info and info.cwd or vim.fn.getcwd(win))
  if not api.nvim_win_is_valid(win) or api.nvim_win_get_buf(win) ~= buf then
    return
  elseif not found then
    if not on_separator then
      Snacks.notifier.notify("No file: " .. name, "warn", { title = "Terminal" })
    end
    return
  end
  local function open(file)
    hide_terminal(buf)
    open_file(file, found.link, target, win)
  end
  leave_terminal_mode(function()
    if #found.files == 1 then
      open(found.files[1])
    else
      choose(found, at, open)
    end
  end)
end

function M.open_under_cursor()
  local cursor = api.nvim_win_get_cursor(0)
  coroutine.wrap(follow)(api.nvim_get_current_win(), cursor[1], cursor[2] + 1, "cursor")
end

function M.open_under_mouse()
  local pos = vim.fn.getmousepos()
  if pos.winid ~= 0 and vim.b[api.nvim_win_get_buf(pos.winid)].markdown_source then
    api.nvim_feedkeys(vim.keycode("<LeftMouse>gx"), "m", false)
    return
  end
  if pos.winid == 0 or pos.line == 0 or vim.bo[api.nvim_win_get_buf(pos.winid)].buftype ~= "terminal" then
    api.nvim_feedkeys(vim.keycode("<C-LeftMouse>"), "n", false)
    return
  end
  coroutine.wrap(follow)(pos.winid, pos.line, vim.fn.virtcol2col(pos.winid, pos.line, pos.column), "mouse")
end

return M
