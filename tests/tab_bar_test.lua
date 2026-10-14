local helpers = require("helpers")
local tab_bar = require("ui.tab_bar")
local api = vim.api
local tests = {}

local function name_of_diff_tab(lines)
  vim.cmd.tabnew()
  local buf = api.nvim_get_current_buf()
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = "change-list"
  local get_lines = api.nvim_buf_get_lines
  api.nvim_buf_get_lines = function(...)
    return #lines == 0 and {} or get_lines(...)
  end
  local ok, names = pcall(tab_bar.names)
  api.nvim_buf_get_lines = get_lines
  vim.cmd("tabclose!")
  assert(ok, names)
  return names[#names].text
end

tests["a tab with a diff is named after its revision"] = function()
  helpers.equal("Changes", name_of_diff_tab({ "Diff: working tree" }))
  helpers.equal("Diff 01234567", name_of_diff_tab({ "Diff: 0123456789abcdef" }))
  helpers.equal("History src/report.lua", name_of_diff_tab({ "History", "src/report.lua" }))
end

tests["a diff whose buffer is just being closed has no lines"] = function()
  helpers.equal("", vim.trim(name_of_diff_tab({})))
end

return tests
