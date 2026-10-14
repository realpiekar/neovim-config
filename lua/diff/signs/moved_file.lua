local api = vim.api
local git = require("git.changes")
local M = {}
local origins = {}

function M.find(buf, repo, path)
  local origin = origins[buf]
  for _, rename in ipairs(git.staged_renames(repo)) do
    if rename.old == path or rename.old == origin then
      origins[buf] = rename.old
      return repo.toplevel .. "/" .. rename.new
    end
  end
  return origin and git.index_text(repo, origin) and repo.toplevel .. "/" .. origin
end

function M.follow(buf, path)
  local old = api.nvim_buf_get_name(buf)
  api.nvim_buf_set_name(buf, path)
  for _, other in ipairs(api.nvim_list_bufs()) do
    if other ~= buf and api.nvim_buf_get_name(other) == old and not api.nvim_buf_is_loaded(other) then
      api.nvim_buf_delete(other, {})
    end
  end
  if not vim.bo[buf].modified then
    api.nvim_buf_call(buf, function()
      vim.cmd("silent edit")
    end)
  end
end

return M
