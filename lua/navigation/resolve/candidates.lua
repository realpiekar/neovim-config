local M = {}

function M.at(path, row, column, end_column, fields)
  local place = { kind = "mention", container = "", path = path, row = row, column = column, end_column = end_column }
  return vim.tbl_extend("force", place, fields)
end

return M
