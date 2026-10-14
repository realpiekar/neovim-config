local api, fn = vim.api, vim.fn
local big_files = require("big_files")
local file_format = require("ui.status_line.file_format")
local languages = require("ui.status_line.languages")
local search_count = require("ui.status_line.search_count")
local selected_text = require("ui.status_line.selected_text")
local unusual_indentation = require("ui.status_line.unusual_indentation")
local M = { search = search_count.text }

local usual_line_digits, usual_column_digits = 3, 3

function M.selection(win, buf)
  return win == api.nvim_get_current_win() and selected_text.size(buf) or nil
end

function M.position(win, buf)
  local line, column = unpack(api.nvim_win_get_cursor(win))
  local characters = big_files.is_big(buf) and column + 1 or fn.charcol(".", win)
  local line_digits = math.max(usual_line_digits, #tostring(api.nvim_buf_line_count(buf)))
  return ("%" .. line_digits .. "d:%-" .. usual_column_digits .. "d"):format(line, characters)
end

function M.percentage(win)
  return api.nvim_eval_statusline("%P", { winid = win }).str
end

local function of_files(read)
  return function(_, buf)
    if vim.bo[buf].buftype == "" then
      return read(buf), "StatusLineNotice"
    end
  end
end

M.line_ending = of_files(file_format.line_ending)
M.encoding = of_files(file_format.encoding)
M.final_newline = of_files(file_format.final_newline)
M.indentation = of_files(unusual_indentation.text)

function M.language(_, buf)
  local filetype = big_files.language(buf)
  if vim.bo[buf].buftype == "" and filetype ~= "" then
    return languages.name(filetype), "StatusLineMuted"
  end
end

return M
