local api, fn = vim.api, vim.fn
local canvas = require("popup.canvas")
local keys = require("popup.keys")
local layout = require("popup.layout")
local mouse = require("popup.mouse")
local prompt = require("popup.prompt")
local window = require("popup.window")
local M = {}

local Editor = setmetatable({}, { __index = prompt.Prompt })
Editor.__index = Editor

function Editor:text()
  return table.concat(api.nvim_buf_get_lines(self.field.buf, 0, -1, false), "\n")
end

function Editor:join_lines() end

function Editor:field_height(rows_above)
  return layout.clamp(canvas.screen_size() - rows_above - 8, 1, self.wanted_height)
end

function Editor:scroll_field(step)
  api.nvim_win_call(self.field.win, function()
    local top = layout.clamp(fn.line("w0") + step, 1, fn.line("$"))
    fn.winrestview({ topline = top, lnum = layout.clamp(fn.line("."), top, top + self.field.height - 1) })
  end)
end

function Editor:bind()
  local buf = self.field.buf
  local function confirm()
    self:confirm()
  end
  local function leave()
    window.close(self)
  end
  local function leave_unchanged()
    if not self.edited then
      window.close(self)
    end
  end
  mouse.bind(self, buf)
  keys.ignore(buf, { "n", "i" }, { "<Tab>", "<S-Tab>", "<F1>", "<C-Space>" })
  keys.ignore(buf, "n", { "<Space>", "<C-w>", "<C-h>", "<C-j>", "<C-k>", "<C-l>" })
  keys.bind(buf, "i", { "<CR>" }, "<CR>")
  keys.bind(buf, { "n", "i", "x" }, { "<C-s>", "<C-CR>" }, confirm)
  keys.bind(buf, "n", { "ZZ" }, confirm)
  keys.bind(buf, { "n", "i", "x" }, { "<C-c>" }, leave)
  keys.bind(buf, "n", { "ZQ" }, leave)
  keys.bind(buf, "n", { "<Esc>", "q" }, leave_unchanged)
end

function M.ask(opts)
  local lines = vim.split(opts.default, "\n", { plain = true })
  prompt.open(Editor, opts, lines, {
    field = { buf = canvas.scratch_buffer(), wraps = true }, natural_width = 76,
    wanted_height = layout.clamp(#lines + 2, 8, 16), keeps_text = true,
    hint = "Ctrl+S accepts, Ctrl+C cancels", gap = opts.label and #opts.label > 0 and { "" } or nil,
  })
end

return M
