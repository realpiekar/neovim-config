local api, fn = vim.api, vim.fn
local words = require("text")
local canvas = require("popup.canvas")
local completion = require("popup.completion")
local dialog_rows = require("popup.dialog_rows")
local keys = require("popup.keys")
local layout = require("popup.layout")
local mouse = require("popup.mouse")
local selected_text = require("popup.selected_text")
local window = require("popup.window")
local M = {}

local all_modes = { "n", "i", "s" }
local ignored_keys = {
  "<Tab>", "<S-Tab>", "<F1>", "<C-Space>", "<C-j>", "<C-n>", "<C-o>", "<C-p>", "<C-x>",
}

local Prompt = {}
Prompt.__index = Prompt
M.Prompt = Prompt

function Prompt:text()
  local text = api.nvim_buf_get_lines(self.field.buf, 0, 1, false)[1]
  return self.keeps_blanks and text or vim.trim(text)
end

function Prompt:layout()
  local screen_rows, columns = canvas.screen_size()
  local width = layout.text_width(math.max(self.natural_width, api.nvim_strwidth(self.title)), columns)
  local rows, field = {}, self.field
  local function add(lines, group)
    for _, line in ipairs(layout.wrap(lines, width)) do
      rows[#rows + 1] = dialog_rows.text(line, width, group)
    end
  end
  add({ "" }, "PopupDialog")
  add({ self.title }, "PopupDialogTitle")
  add({ "" }, "PopupDialog")
  add(self.label, "PopupDialog")
  add(self.gap or {}, "PopupDialog")
  field.row = #rows + 1
  field.height = self:field_height(#rows)
  for _ = 1, field.height + 2 do
    rows[#rows + 1] = { { (" "):rep(width + 4), "PopupDialog", "field" } }
  end
  add({ field.error or self.hint or completion.hint(self) or "" }, field.error and "PopupDialogError" or "PopupDialog")
  add({ "" }, "PopupDialog")
  rows[#rows + 1] = dialog_rows.buttons(self, self.buttons, width)
  add({ "" }, "PopupDialog")
  return rows, layout.centered(#rows + 2, width + 6, screen_rows, columns)
end

function Prompt:field_height()
  return 1
end

function Prompt:validate()
  local problem = self.check and self.check(self:text())
  self.problem = problem and words.clean(problem) or nil
  self.field.error = self.edited and self.problem or nil
  self.focus.disabled = self.problem ~= nil
end

function Prompt:replace_text(text)
  if fn.mode() == "s" then
    selected_text.type_at(self.field, 0)
  end
  api.nvim_buf_set_lines(self.field.buf, 0, -1, false, { text })
  api.nvim_win_set_cursor(self.field.win, { 1, #text })
end

function Prompt:join_lines()
  local lines = api.nvim_buf_get_lines(self.field.buf, 0, -1, false)
  if #lines > 1 then
    self:replace_text(vim.trim(table.concat(vim.tbl_map(vim.trim, lines), " ")))
  end
end

function Prompt:start_typing()
  if self.selected_text then
    selected_text.select(self.field, self.selected_text)
  else
    vim.cmd("startinsert!")
  end
end

function Prompt:type_after_paste()
  if self.selected_text and fn.mode() == "n" then
    self.selected_text = nil
    selected_text.type_at(self.field, fn.col("."))
  end
end

function Prompt:edit()
  if self.closed then
    return
  end
  self.edited = true
  self:join_lines()
  self:type_after_paste()
  self:validate()
  canvas.draw(self)
end

function Prompt:confirm()
  self:edit()
  if self.problem then
    return
  end
  local text = self:text()
  window.close(self, function()
    self.submit(text)
  end)
end

function Prompt:put_cursor(line, column)
  if fn.mode() == "s" then
    selected_text.type_at(self.field, column)
  else
    api.nvim_win_set_cursor(self.field.win, { line, column })
  end
end

function Prompt:click(target)
  if target == "field" then
    local pointer = fn.getmousepos()
    if pointer.winid == self.field.win and pointer.column > 0 then
      self:put_cursor(pointer.line, pointer.column - 1)
    end
  elseif target == self.focus then
    mouse.ignore_second_click()
    self:confirm()
  else
    mouse.ignore_second_click()
    window.close(self)
  end
end

function Prompt:bind()
  local buf = self.field.buf
  mouse.bind(self, buf)
  keys.ignore(buf, all_modes, ignored_keys)
  keys.bind(buf, all_modes, { "<CR>" }, function()
    self:confirm()
  end)
  keys.bind(buf, all_modes, { "<Esc>", "<C-c>" }, function()
    window.close(self)
  end)
  if self.completion then
    completion.bind(self)
  end
  if self.selected_text then
    selected_text.bind(self.field, self.selected_text)
  end
end

function M.open(kind, opts, lines, fields)
  local confirm = { label = words.clean(opts.verb or "OK") }
  local prompt = setmetatable(vim.tbl_extend("error", {
    title = words.clean(opts.title), label = layout.clean_lines(opts.label), check = opts.check, submit = opts.submit,
    buttons = { { label = "Cancel" }, confirm }, focus = confirm, waits_for_answer = true,
    on_cancel = opts.on_cancel, resumes_mode = opts.resumes_mode,
  }, fields), kind)
  api.nvim_buf_set_lines(prompt.field.buf, 0, -1, false, lines)
  if prompt.keeps_text then
    vim.bo[prompt.field.buf].undolevels = vim.go.undolevels
  end
  api.nvim_buf_attach(prompt.field.buf, false, {
    on_lines = vim.schedule_wrap(function()
      prompt:edit()
    end),
  })
  prompt:validate()
  window.open(prompt)
end

local function default_text(opts)
  local text = opts.default or ""
  return opts.keeps_blanks and (text:gsub("\n", " ")) or words.clean(text)
end

function M.ask(opts)
  M.open(Prompt, opts, { default_text(opts) }, {
    field = { buf = canvas.scratch_buffer() }, natural_width = 56, keeps_blanks = opts.keeps_blanks,
    completion = opts.completion, selected_text = opts.selected_text,
  })
end

return M
