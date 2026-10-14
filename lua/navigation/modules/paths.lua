local M = {}

function M.join(...)
  local parts = vim.tbl_filter(function(part)
    return part ~= ""
  end, { ... })
  return table.concat(parts, "/")
end

function M.parent(path)
  return path:match("^(.*)/[^/]*$") or ""
end

function M.up_to_root(path)
  local folders, folder = {}, M.parent(path)
  while folder ~= "" do
    table.insert(folders, folder)
    folder = M.parent(folder)
  end
  table.insert(folders, "")
  return folders
end

function M.normalize(path)
  return vim.fs.normalize("/" .. path):sub(2)
end

return M
