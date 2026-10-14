local recent = require("ui.search.recent")

local api = vim.api
local M = {}

local recent_limit = 60

local function file_of(buf)
  local name = api.nvim_buf_get_name(buf)
  if vim.bo[buf].buftype == "" and name ~= "" and vim.uv.fs_stat(name) then
    return vim.uv.fs_realpath(name)
  end
end

local function write_copy(buf, path)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(api.nvim_buf_get_lines(buf, 0, -1, false), path)
end

local function shown_name(buf)
  local name = api.nvim_buf_get_name(buf)
  return name == "" and "[No Name]" or vim.fn.fnamemodify(name, ":.")
end

function M.buffer_files(bufs, cwd, folder)
  local files, unsaved = {}, vim.empty_dict()
  for _, buf in ipairs(bufs) do
    local file = file_of(buf)
    if file and not vim.bo[buf].modified then
      table.insert(files, vim.fs.relpath(cwd, file) or file)
    elseif api.nvim_buf_is_loaded(buf) then
      local name = shown_name(buf)
      local path = ("%s/buffer%d/%s"):format(folder, buf, name)
      write_copy(buf, path)
      unsaved[path] = { buf = buf, entry_prefix = ("[%d]%s"):format(buf, require("fzf-lua.utils").nbsp), name = name }
      table.insert(files, path)
    end
  end
  return files, unsaved
end

function M.open_buffers()
  return vim.tbl_map(function(buffer)
    return buffer.bufnr
  end, recent.buffers(function(buffer)
    return buffer.listed == 1
  end))
end

function M.folder(buf)
  local file = file_of(buf)
  return file and vim.fs.dirname(file)
end

function M.recent_files(buf, cwd)
  return vim.tbl_map(function(path)
    return vim.fs.relpath(cwd, path)
  end, vim.list_slice(recent.paths(cwd, buf), 1, recent_limit))
end

return M
