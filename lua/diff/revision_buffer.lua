local api, fn = vim.api, vim.fn
local M = {}
local retained = {}

local function find_buffer(name)
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_get_name(buf) == name then
      return buf, api.nvim_buf_is_loaded(buf)
    end
  end
end

local function fill(buf, text)
  local file = fn.tempname()
  local handle = assert(io.open(file, "wb"))
  handle:write(text)
  handle:close()
  api.nvim_buf_call(buf, function()
    vim.cmd("silent noautocmd keepalt 0read ++edit " .. fn.fnameescape(file))
  end)
  os.remove(file)
  vim.cmd("noautocmd bwipeout " .. fn.bufnr(file))
  api.nvim_buf_set_lines(buf, -2, -1, false, {})
end

function M.parse(name)
  local gitdir, revision, path = name:match("^changes://(.-)//(:?[^:]*):(.+)$")
  return gitdir and { gitdir = gitdir, revision = revision, path = path }
end

function M.open(origin, revision, path)
  local name = ("changes://%s//%s:%s"):format(origin.id, revision, path)
  local buf, loaded = find_buffer(name)
  if loaded then
    return buf, false, true
  end
  local text = origin.read(revision, path)
  if not text then
    error(("%s does not exist in %s"):format(path, revision), 0)
  end
  buf, loaded = find_buffer(name)
  if loaded then
    return buf, false, true
  elseif buf then
    api.nvim_buf_delete(buf, { force = true })
  end
  buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_name(buf, name)
  vim.bo[buf].buftype = "nowrite"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].undolevels = -1
  local function load()
    vim.bo[buf].modifiable = true
    fill(buf, text)
    vim.bo[buf].modified = false
    vim.bo[buf].modifiable = false
    local filetype, prepare = vim.filetype.match({ buf = buf, filename = origin.folder .. "/" .. path })
    if prepare then
      prepare(buf)
    end
    vim.bo[buf].filetype = filetype or ""
  end
  load()
  api.nvim_create_autocmd("BufReadCmd", { buffer = buf, callback = load })
  return buf, true, false
end

function M.retain(buf, created, loaded)
  local entry = retained[buf]
  if not entry then
    entry = { count = 0, bufhidden = vim.bo[buf].bufhidden, created = created, loaded = loaded }
    retained[buf] = entry
  end
  entry.count = entry.count + 1
  vim.bo[buf].bufhidden = "hide"
end

function M.release(buf, keep)
  local entry = retained[buf]
  if not entry then
    return
  end
  entry.count = entry.count - 1
  if entry.count > 0 then
    return
  end
  retained[buf] = nil
  if not api.nvim_buf_is_valid(buf) then
    return
  end
  if vim.bo[buf].bufhidden == "hide" then
    vim.bo[buf].bufhidden = entry.bufhidden
  end
  if not keep and not entry.loaded and not vim.bo[buf].modified and #fn.win_findbuf(buf) == 0 then
    pcall(api.nvim_buf_delete, buf, { unload = not entry.created })
  end
end

return M
