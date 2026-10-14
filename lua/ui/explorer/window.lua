local text = require("text")

local api = vim.api
local M = {}

local MIN_WIDTH = 40
local MAX_SCREEN_SHARE = 0.4

local function row_width(item)
  local depth = 0
  local parent = item.parent
  while parent do
    depth = depth + 1
    parent = parent.parent
  end
  return 2 * depth + 3 + vim.fn.strdisplaywidth(vim.fn.fnamemodify(item.file, ":t"))
end

function M.fitting_width(items, columns)
  local widest = 0
  for _, item in ipairs(items) do
    widest = math.max(widest, row_width(item))
  end
  return math.min(math.max(widest + 3, MIN_WIDTH), math.floor(columns * MAX_SCREEN_SHARE))
end

local function fit_width(picker)
  if picker.closed or not picker.layout.root:valid() then
    return
  end
  local root = picker.layout.root.win
  local width = M.fitting_width(picker.list.items, vim.o.columns)
  if width == api.nvim_win_get_width(root) then
    return
  end
  picker.layout.opts.layout.width = width
  api.nvim_win_set_width(root, width)
  api.nvim_win_call(root, function()
    vim.cmd("horizontal wincmd =")
  end)
end

local function fit_width_on_change(picker)
  local pending = false
  local function fit()
    pending = false
    fit_width(picker)
  end
  api.nvim_buf_attach(picker.list.win.buf, false, {
    on_lines = function()
      if picker.closed then
        return true
      end
      if not pending then
        pending = true
        vim.schedule(fit)
      end
    end,
  })
  fit()
end

local function mark_active_file(picker)
  picker.list.update_cursorline = function(list)
    if not list.win:win_valid() then
      return
    end
    local win = list.win.win
    Snacks.util.wo(win, {
      cursorline = list:count() > 0,
      winhighlight = Snacks.util.winhl(vim.wo[win].winhighlight, {
        CursorLine = picker:is_focused() and "SnacksPickerListCursorLine" or "ExplorerActiveFile",
      }),
    })
  end
  picker.list:update_cursorline()
end

function M.attach(picker)
  text.name_buffer(picker.list.win.buf, "\u{f07b} " .. vim.fs.basename(picker:cwd()))
  mark_active_file(picker)
  fit_width_on_change(picker)
end

return M
