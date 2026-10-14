local api = vim.api
local M = {}

local event_group = api.nvim_create_augroup("navigation_preview", {})
local most_columns, narrowest = 120, 40
local shown

local function is_open()
  return shown ~= nil and api.nvim_win_is_valid(shown.win)
end

local function cursor()
  return { api.nvim_get_current_win(), api.nvim_get_current_buf(), api.nvim_win_get_cursor(0) }
end

function M.close()
  api.nvim_clear_autocmds({ group = event_group })
  if is_open() then
    api.nvim_win_close(shown.win, true)
  end
  shown = nil
end

function M.focus()
  if is_open() then
    api.nvim_set_current_win(shown.win)
  end
  return is_open()
end

local function follow_cursor()
  local opened_at = cursor()
  api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "InsertEnter", "BufEnter", "WinScrolled" }, {
    group = event_group,
    callback = function()
      local is_inside = is_open() and api.nvim_get_current_win() == shown.win
      if not is_inside and not vim.deep_equal(opened_at, cursor()) then
        vim.schedule(M.close)
      end
    end,
  })
end

local function widest(lines, first, last, indent)
  local width = narrowest
  for row = first, last do
    width = math.max(width, vim.fn.strdisplaywidth(lines[row + 1]:sub(indent + 1)) + 2)
  end
  return width
end

local function common_indent(lines, first, last)
  local indent
  for row = first, last do
    local spaces = lines[row + 1]:find("%S") and #lines[row + 1]:match("^%s*")
    indent = spaces and math.min(indent or spaces, spaces) or indent
  end
  return indent or 0
end

local function placed_at_cursor(content)
  local above = vim.fn.screenrow() - 1
  local below = vim.o.lines - vim.o.cmdheight - above - 2
  local wanted = content.last - content.first + 1
  local border = 2
  local is_below = below >= wanted + border or below >= above
  local columns = widest(content.lines, content.first, content.last, content.indent)
  return {
    relative = "cursor", row = is_below and 1 or 0, col = 0, anchor = is_below and "NW" or "SW",
    height = math.max(1, math.min(wanted, (is_below and below or above) - border)),
    width = math.min(columns, most_columns, vim.o.columns - 4),
    style = "minimal", border = "rounded", title = " " .. content.title .. " ",
  }
end

local function new_buffer(content)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, content.lines)
  vim.bo[buf].bufhidden, vim.bo[buf].modifiable, vim.bo[buf].tabstop = "wipe", false, content.tabstop
  if content.language then
    pcall(vim.treesitter.start, buf, content.language)
  end
  return buf
end

local function map_keys(buf, open)
  local function map(key, action, description)
    vim.keymap.set("n", key, action, { buffer = buf, nowait = true, desc = description })
  end
  local function open_here()
    local row, column = unpack(api.nvim_win_get_cursor(0))
    M.close()
    open(row - 1, column)
  end
  map("q", M.close, "Close")
  map("<Esc>", M.close, "Close")
  map("<CR>", open_here, "Open File")
  map("gd", open_here, "Open File")
end

function M.open(content, open)
  M.close()
  content.last = math.min(content.last, #content.lines - 1)
  content.indent = common_indent(content.lines, content.first, content.last)
  local buf = new_buffer(content)
  local win = api.nvim_open_win(buf, false, placed_at_cursor(content))
  shown = { win = win }
  vim.wo[win].wrap, vim.wo[win].foldenable, vim.wo[win].scrolloff = false, false, 0
  map_keys(buf, open)
  api.nvim_win_call(win, function()
    vim.fn.winrestview({
      topline = content.first + 1, lnum = content.row + 1, col = math.max(content.column, content.indent), leftcol = content.indent,
    })
  end)
  follow_cursor()
end

return M
