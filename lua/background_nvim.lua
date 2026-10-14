local M = {}

local longest_socket_path = 103

local function fits_sockets(folder)
  local folder_of_user, own_folder = vim.fs.basename(vim.fs.dirname(folder)), vim.fs.basename(folder)
  return #vim.fs.joinpath(folder, folder_of_user, own_folder, "0") <= longest_socket_path
end

function M.environment()
  local folder_removed_with_the_editor = vim.fs.dirname(vim.fn.tempname())
  return {
    XDG_RUNTIME_DIR = folder_removed_with_the_editor,
    TMPDIR = fits_sockets(folder_removed_with_the_editor) and folder_removed_with_the_editor or nil,
  }
end

function M.command(arguments)
  local command = { "env" }
  for name, value in vim.spairs(M.environment()) do
    table.insert(command, name .. "=" .. value)
  end
  table.insert(command, vim.v.progpath)
  return vim.list_extend(command, arguments)
end

return M
