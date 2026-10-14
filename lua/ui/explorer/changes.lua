local M = {}

function M.shown_path(path)
  return vim.fn.fnamemodify(path, ":~:.")
end

function M.show(picker, changed_folders, target)
  local tree = require("snacks.explorer.tree")
  for _, folder in ipairs(changed_folders) do
    tree:refresh(folder)
  end
  require("snacks.explorer.actions").update(picker, { target = target })
end

return M
