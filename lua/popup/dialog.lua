local api = vim.api
local words = require("text")
local canvas = require("popup.canvas")
local dialog_rows = require("popup.dialog_rows")
local keys = require("popup.keys")
local layout = require("popup.layout")
local mouse = require("popup.mouse")
local window = require("popup.window")
local M = {}

local Dialog = {}
Dialog.__index = Dialog

function Dialog:wrapped(width)
  if self.wrapped_width ~= width then
    self.wrapped_width = width
    self.lines = layout.wrap(self.text, width)
  end
  return self.lines
end

function Dialog:title_rows(width)
  local rows = {}
  for index, line in ipairs(layout.wrap({ self.title }, self.danger and width - 2 or width)) do
    if self.danger then
      rows[index] = {
        { index == 1 and "  \u{f071} " or "    ", "PopupDialogWarning" },
        { words.pad(line, width), "PopupDialogTitle" },
      }
    else
      rows[index] = dialog_rows.text(line, width, "PopupDialogTitle")
    end
  end
  return rows
end

function Dialog:layout()
  local screen_rows, columns = canvas.screen_size()
  local width = layout.text_width(self.natural_width, columns)
  local titles, text = self:title_rows(width), self:wrapped(width)
  local buttons = dialog_rows.split_buttons(self.buttons, width)
  local blank = dialog_rows.text("", width, "PopupDialog")
  local rows = { blank }
  vim.list_extend(rows, titles)
  rows[#rows + 1] = blank
  self.shown = layout.clamp(screen_rows - #titles - #buttons - 6, 1, math.max(1, #text))
  self.top = layout.clamp(self.top, 1, math.max(1, #text - self.shown + 1))
  for index = 1, math.min(self.shown, #text) do
    local bar = layout.scrollbar(index, self.top, self.shown, #text)
    rows[#rows + 1] = dialog_rows.text(text[self.top + index - 1], width, "PopupDialog", bar)
  end
  if #text > 0 then
    rows[#rows + 1] = blank
  end
  for _, line in ipairs(buttons) do
    rows[#rows + 1] = dialog_rows.buttons(self, line, width)
  end
  rows[#rows + 1] = blank
  return rows, layout.centered(#rows + 2, width + 6, screen_rows, columns)
end

function Dialog:choose(button)
  window.close(self, button.action)
end

function Dialog:click(button)
  mouse.ignore_second_click()
  self:choose(button)
end

function Dialog:highlighted()
  return self.focus
end

function Dialog:highlight(button)
  self.focus = button
  canvas.draw(self)
end

function Dialog:move_focus(delta)
  for index, button in ipairs(self.buttons) do
    if button == self.focus then
      return self:highlight(self.buttons[(index + delta - 1) % #self.buttons + 1])
    end
  end
end

function Dialog:bind()
  mouse.bind(self, self.buf)
  keys.ignore(self.buf, "n", keys.commands())
  keys.bind_first_letters(self, self.buttons)
  for step, step_keys in pairs({ [-1] = { "h", "<Left>", "<S-Tab>" }, [1] = { "l", "<Right>", "<Tab>" } }) do
    keys.bind(self.buf, "n", step_keys, function()
      self:move_focus(step)
    end)
  end
  for step, step_keys in pairs({ [-1] = { "k", "<Up>" }, [1] = { "j", "<Down>" } }) do
    keys.bind(self.buf, "n", step_keys, function()
      window.scroll(self, step)
    end)
  end
  keys.bind(self.buf, "n", { "<CR>" }, function()
    self:choose(self.focus)
  end)
  keys.bind(self.buf, "n", { "<Esc>", "q", "<C-c>" }, function()
    window.close(self)
  end)
end

local function create(opts)
  local dialog = setmetatable({
    title = words.clean(opts.title), text = layout.clean_lines(opts.text), buttons = {}, top = 1,
    waits_for_answer = true, blocks = opts.blocks, resumes_mode = opts.resumes_mode, on_cancel = opts.on_cancel,
  }, Dialog)
  for index, button in ipairs(opts.buttons or { { label = "OK" } }) do
    dialog.buttons[index] = { label = words.clean(button.label), action = button.action, danger = button.danger }
    dialog.danger = dialog.danger or button.danger
    if not button.danger then
      dialog.focus = dialog.focus or dialog.buttons[index]
    end
  end
  dialog.focus = dialog.buttons[opts.default] or dialog.focus or dialog.buttons[1]
  dialog.natural_width = math.max(
    layout.widest(dialog.text), api.nvim_strwidth(dialog.title) + 2, dialog_rows.buttons_width(dialog.buttons))
  return dialog
end

function M.open(opts)
  local dialog = create(opts)
  window.open(dialog)
  return function()
    window.close(dialog, dialog.on_cancel or function() end)
  end
end

function M.wait_for_answer(opts)
  local answer
  local buttons = {}
  for index, button in ipairs(opts.buttons or { { label = "OK" } }) do
    buttons[index] = vim.tbl_extend("force", button, {
      action = function()
        answer = index
      end,
    })
  end
  M.open(vim.tbl_extend("force", opts, { buttons = buttons, blocks = true }))
  return answer
end

return M
