local api, fn = vim.api, vim.fn
local layout = require("popup.layout")
local words = require("text")
local M = {}

local marks = api.nvim_create_namespace("popup")

function M.screen_size()
  return vim.o.lines - vim.o.cmdheight, vim.o.columns
end

function M.scratch_buffer()
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].undolevels = -1
  words.name_buffer(buf, vim.fs.basename(api.nvim_buf_get_name(0)) .. " ")
  return buf
end

local function is_open(pane)
  return pane.win and api.nvim_win_is_valid(pane.win)
end

local function paint(popup, rows)
  local lines, spans = {}, {}
  popup.cells = {}
  for index, row in ipairs(rows) do
    lines[index], spans[index], popup.cells[index] = layout.join_chunks(row)
  end
  api.nvim_buf_clear_namespace(popup.buf, marks, 0, -1)
  vim.bo[popup.buf].modifiable = true
  api.nvim_buf_set_lines(popup.buf, 0, -1, false, lines)
  vim.bo[popup.buf].modifiable = false
  for index, row_spans in ipairs(spans) do
    for _, span in ipairs(row_spans) do
      api.nvim_buf_set_extmark(popup.buf, marks, index - 1, span.first, { end_col = span.last, hl_group = span.group })
    end
  end
end

local function style_window(win, group, border, wraps)
  for name, value in pairs({
    wrap = wraps or false, linebreak = wraps or false, foldmethod = "manual", foldenable = false,
    scrolloff = 0, sidescrolloff = 0, winfixbuf = true, eventignorewin = "all,-WinLeave",
    winhighlight = ("Normal:%s,NormalFloat:%s,EndOfBuffer:%s,FloatBorder:%s"):format(group, group, group, border),
  }) do
    api.nvim_set_option_value(name, value, { scope = "local", win = win })
  end
end

local function show(pane, enter, config, group, border)
  config = vim.tbl_extend("error", config, { relative = "editor", style = "minimal", border = "rounded" })
  if not is_open(pane) then
    pane.win = api.nvim_open_win(pane.buf, enter, config)
  elseif not vim.deep_equal(config, pane.config) then
    api.nvim_win_set_config(pane.win, config)
  end
  if pane.edge ~= border then
    style_window(pane.win, group, border, pane.wraps)
  end
  pane.config = config
  pane.edge = border
end

function M.draw(popup)
  local rows, config = popup:layout()
  local field = popup.field
  paint(popup, rows)
  config.height = #rows
  config.zindex = 150
  show(popup, not field, config, "PopupMenu", "PopupBorder")
  if field then
    show(field, true, {
      row = config.row + field.row, col = config.col + 3, width = config.width - 6, height = field.height, zindex = 151,
    }, "PopupInput", field.error and "PopupInputBorderError" or "PopupInputBorder")
  end
end

function M.under_pointer(popup)
  local mouse, box = fn.getmousepos(), popup.config
  local row, col = mouse.screenrow - box.row - 1, mouse.screencol - box.col - 1
  if row < 0 or row > box.height + 1 or col < 0 or col > box.width + 1 then
    return "outside"
  end
  for _, cell in ipairs(popup.cells[row] or {}) do
    if col >= cell.first and col <= cell.last then
      return cell.target
    end
  end
end

return M
