local M = {}

function M.readable(text)
  return (text:gsub("%c", " "))
end

function M.indented(paths)
  return "\n  " .. table.concat(vim.tbl_map(M.readable, paths), "\n  ")
end

function M.tidy(message)
  local lines = {}
  for line in vim.gsplit(message or "", "\n", { plain = true }) do
    lines[#lines + 1] = (line:gsub("%s+$", ""))
  end
  return (table.concat(lines, "\n"):gsub("^\n+", ""):gsub("\n+$", ""))
end

return M
