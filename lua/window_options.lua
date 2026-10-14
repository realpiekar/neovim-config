local M = {}

function M.inherited_value(name)
  local option = vim.api.nvim_get_option_info2(name, {})
  if not option.global_local then
    return vim.go[name]
  end
  return option.type == "number" and -1 or ""
end

return M
