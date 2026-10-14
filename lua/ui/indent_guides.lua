local big_files = require("big_files")
local comparison_tab = require("diff.comparison_tab")
local indent_scope = require("ui.indent_scope")
local indentation = require("ui.indentation")

local api = vim.api
local M = {}

local line = "▏"
local most_emphasized_lines = 10000
local not_code = {}
for _, filetype in ipairs({
  "", "asciidoc", "csv", "diff", "gitcommit", "gitrebase", "help", "log", "mail", "markdown", "org", "rst",
  "tex", "text", "tsv", "typst",
}) do
  not_code[filetype] = true
end

local function holds_code(buf)
  return vim.bo[buf].buftype == "" and not not_code[vim.bo[buf].filetype] and not big_files.is_big(buf)
end

local function has_quick_blocks(buf)
  return holds_code(buf) and api.nvim_buf_line_count(buf) <= most_emphasized_lines
end

local function is_floating(win)
  return api.nvim_win_get_config(win).relative ~= ""
end

local function wants_guides(buf, win)
  return holds_code(buf) and not is_floating(win) and not comparison_tab.is_compared(win)
end

local function follow_file_indentation()
  local guides = require("snacks.indent")
  local draw = guides.on_win
  guides.on_win = function(win, buf, top, bottom)
    local options = vim.bo[buf]
    local shiftwidth = options.shiftwidth
    options.shiftwidth = indentation.step(buf)
    local ok, problem = pcall(draw, win, buf, top, bottom)
    options.shiftwidth = shiftwidth
    assert(ok, problem)
  end
end

M.config = {
  indent = { char = line },
  scope = { char = line, cursor = false, treesitter = { enabled = false }, filter = has_quick_blocks },
  animate = { enabled = false },
  filter = wants_guides,
  config = function()
    follow_file_indentation()
    indent_scope.leave_ended_blocks()
  end,
}

return M
