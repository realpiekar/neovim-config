local layout = require("popup.layout")
local M = {}

function M.read(prompt, fallback)
  local lines = layout.clean_lines(prompt)
  local title = vim.trim(table.remove(lines, 1) or ""):gsub("%s*[:>]$", "")
  return title ~= "" and title or fallback, lines
end

return M
