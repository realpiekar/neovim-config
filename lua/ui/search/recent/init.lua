local scratch = require("ui.scratch")
local usage = require("ui.search.recent.usage")
local M = {}

local most_files = 1000
local unwanted = { "/%.git/", "/nvim/runtime/doc/", "/lazy/[^/]+/doc/" }

function M.buffers(is_wanted_buffer, first_buf)
  local buffers = vim.tbl_filter(function(buffer)
    return vim.bo[buffer.bufnr].buftype == "" and is_wanted_buffer(buffer)
  end, vim.fn.getbufinfo())
  table.sort(buffers, function(a, b)
    if a.lastused ~= b.lastused then
      return a.lastused > b.lastused
    end
    return a.bufnr == first_buf and b.bufnr ~= first_buf
  end)
  return buffers
end

local function was_open(buffer)
  return buffer.name ~= "" and (buffer.listed == 1 or buffer.lastused > 0)
end

local function is_unwanted(path)
  return scratch.is_scratch(path) or vim.iter(unwanted):any(function(pattern)
    return path:find(pattern) ~= nil
  end)
end

local function is_wanted(path)
  local stat = vim.uv.fs_stat(path)
  return stat ~= nil and stat.type == "file" and not is_unwanted(path)
end

function M.paths(root, first_buf, left_out)
  local seen, paths = {}, {}
  if left_out then
    seen[left_out] = true
  end
  local function add(path)
    if #paths < most_files and not seen[path] and (not root or vim.startswith(path, root .. "/")) then
      seen[path] = true
      if is_wanted(path) then
        table.insert(paths, path)
      end
    end
  end
  for _, buffer in ipairs(M.buffers(was_open, first_buf)) do
    add(buffer.name)
  end
  vim.iter(usage.by_time(usage.entries())):each(add)
  vim.iter(vim.v.oldfiles):each(add)
  return paths
end

return M
