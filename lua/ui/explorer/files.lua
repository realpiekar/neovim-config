local api = vim.api
local M = {}

local function buffers_at(path)
  return vim.tbl_filter(function(buf)
    local name = vim.fs.normalize(api.nvim_buf_get_name(buf))
    return name == path or vim.startswith(name, path .. "/")
  end, api.nvim_list_bufs())
end

local function follow(buf, name)
  if not api.nvim_buf_is_loaded(buf) then
    return api.nvim_buf_set_name(buf, name)
  end
  api.nvim_buf_call(buf, function()
    vim.cmd.file({ name, magic = { file = false }, mods = { keepalt = true, silent = true } })
    if not vim.bo.modified then
      local view = vim.fn.winsaveview()
      vim.cmd("silent keepalt edit")
      vim.fn.winrestview(view)
    end
  end)
end

function M.is_taken(path, source_path)
  local target, source = vim.uv.fs_lstat(path), source_path and vim.uv.fs_lstat(source_path)
  return target ~= nil and not (source and source.ino == target.ino and source.dev == target.dev)
end

local function rename(from, to)
  from, to = vim.fs.normalize(from), vim.fs.normalize(to)
  if M.is_taken(to, from) then
    vim.notify("Already exists: " .. vim.fn.fnamemodify(to, ":~:."), vim.log.levels.WARN)
    return false
  end
  Snacks.bufdelete({ file = to })
  if vim.iter(buffers_at(to)):any(api.nvim_buf_is_loaded) then
    return false
  end
  vim.fn.mkdir(vim.fs.dirname(to), "p")
  if vim.fn.rename(from, to) ~= 0 then
    vim.notify("Failed to rename " .. vim.fn.fnamemodify(from, ":~:."), vim.log.levels.ERROR)
    return false
  end
  for _, buf in ipairs(buffers_at(from)) do
    follow(buf, to .. vim.fs.normalize(api.nvim_buf_get_name(buf)):sub(#from + 1))
  end
  for _, buf in ipairs(buffers_at(from)) do
    api.nvim_buf_delete(buf, { force = true })
  end
  return true
end

function M.setup()
  require("snacks.rename")._rename = rename
  local bufdelete = require("snacks.bufdelete")
  local delete = bufdelete.delete
  bufdelete.delete = function(opts)
    if type(opts) ~= "table" or not opts.file then
      return delete(opts)
    end
    for _, buf in ipairs(buffers_at(vim.fs.normalize(opts.file))) do
      delete({ buf = buf, force = opts.force, wipe = opts.wipe })
    end
  end
end

return M
