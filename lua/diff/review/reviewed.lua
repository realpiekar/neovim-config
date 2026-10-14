local api = vim.api
local registry = require("diff.registry")
local missing_mode = require("git.objects").missing_mode
local M = {}
local store_file = vim.fn.stdpath("state") .. "/reviewed.json"
local store_days = 90
local contents = {}

local function read_store()
  local file = io.open(store_file, "rb")
  if not file then
    return {}
  end
  local ok, store = pcall(vim.json.decode, file:read("*a"))
  file:close()
  return ok and type(store) == "table" and store or {}
end

local function write_store(store)
  local oldest = os.time() - store_days * 86400
  for signature, time in pairs(store) do
    if time < oldest then
      store[signature] = nil
    end
  end
  local temporary = store_file .. "." .. vim.fn.getpid()
  local file = assert(io.open(temporary, "wb"))
  file:write(vim.json.encode(next(store) and store or vim.empty_dict()))
  file:close()
  assert(vim.uv.fs_rename(temporary, store_file))
end

local function content_id(path)
  local stat = vim.uv.fs_lstat(path)
  if not stat then
    return "missing"
  elseif stat.type ~= "file" then
    return stat.type .. (vim.uv.fs_readlink(path) or stat.mtime.sec)
  end
  local stamp = ("%d.%d.%d"):format(stat.mtime.sec, stat.mtime.nsec, stat.size)
  if not contents[path] or contents[path].stamp ~= stamp then
    local file = io.open(path, "rb")
    contents[path] = { stamp = stamp, id = file and vim.fn.sha256(vim.base64.encode(file:read("*a"))) or stamp }
    if file then
      file:close()
    end
  end
  return contents[path].id
end

local function signature(panel, entry)
  local content = panel.target and entry.oid or content_id(panel.origin.folder .. "/" .. entry.path)
  local old = entry.old_mode == missing_mode and "\n" or entry.old_oid .. "\n" .. entry.mode
  return vim.fn.sha256(table.concat({ entry.path, old, content }, "\n"))
end

function M.load(panel)
  local store = panel.origin.repo and read_store() or {}
  local count = 0
  panel.reviewed = {}
  for index, entry in ipairs(panel.entries) do
    if next(store) and store[signature(panel, entry)] then
      panel.reviewed[index] = true
      count = count + 1
    end
  end
  return count
end

local function selected_files(panel)
  if api.nvim_get_current_win() ~= panel.panel_win then
    return panel.current_file, panel.current_file
  end
  local node = panel.rows[api.nvim_win_get_cursor(panel.panel_win)[1]]
  return node and node.first or 0, node and node.last or 0
end

local function go_to_next(panel, last)
  for offset = 0, #panel.entries - 1 do
    local index = (last + offset) % #panel.entries + 1
    if not panel.reviewed[index] then
      return panel:go_to(index)
    end
  end
  vim.notify("All files reviewed")
end

function M.toggle()
  local panel = registry.current_panel()
  if not panel or #panel.entries == 0 then
    vim.notify("No diff panel in this tab", vim.log.levels.WARN)
    return
  elseif not panel.origin.repo then
    vim.notify("Only changes from Git can be marked as reviewed", vim.log.levels.WARN)
    return
  end
  local first, last = selected_files(panel)
  if first < 1 then
    return
  end
  M.load(panel)
  local mark = false
  for index = first, last do
    mark = mark or not panel.reviewed[index]
  end
  local store = read_store()
  for index = first, last do
    store[signature(panel, panel.entries[index])] = mark and os.time() or nil
  end
  write_store(store)
  panel:paint()
  if mark then
    go_to_next(panel, last)
  end
end

return M
