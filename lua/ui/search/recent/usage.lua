local M = {}

local day_s = 24 * 60 * 60
local half_life_s, most_files = 7 * day_s, 2000
local most_points_for_recent, most_points_for_often, often = 60, 60, 20
local visits, last_path = {}, nil

local function store()
  return vim.fn.stdpath("state") .. "/file_usage.json"
end

local function decayed(entry, time_s)
  return entry.count * 2 ^ (-math.max(0, time_s - entry.time_s) / half_life_s)
end

local function merged(one, other)
  if not one or not other then
    return one or other
  end
  local time_s = math.max(one.time_s, other.time_s)
  return { time_s = time_s, count = decayed(one, time_s) + decayed(other, time_s) }
end

local function read()
  local file = io.open(store(), "rb")
  if not file then
    return {}
  end
  local ok, entries = pcall(vim.json.decode, file:read("*a"))
  file:close()
  return ok and type(entries) == "table" and entries or {}
end

function M.entries()
  local entries = read()
  for path, visit in pairs(visits) do
    entries[path] = merged(entries[path], visit)
  end
  return entries
end

function M.by_time(entries)
  local paths = vim.tbl_keys(entries)
  table.sort(paths, function(a, b)
    if entries[a].time_s ~= entries[b].time_s then
      return entries[a].time_s > entries[b].time_s
    end
    return a < b
  end)
  return paths
end

function M.visit(path, time_s)
  if path ~= last_path then
    last_path = path
    visits[path] = merged(visits[path], { time_s = time_s, count = 1 })
  end
end

function M.save()
  if vim.tbl_isempty(visits) then
    return
  end
  local entries, kept = M.entries(), {}
  for _, path in ipairs(vim.list_slice(M.by_time(entries), 1, most_files)) do
    kept[path] = entries[path]
  end
  local temporary = ("%s.%d"):format(store(), vim.uv.os_getpid())
  vim.fn.mkdir(vim.fs.dirname(temporary), "p")
  local file = io.open(temporary, "wb")
  if file then
    file:write(vim.json.encode(kept))
    file:close()
    vim.uv.fs_rename(temporary, store())
    visits = {}
  end
end

function M.bonuses(root, time_s)
  local bonuses, prefix = {}, root .. "/"
  for path, entry in pairs(M.entries()) do
    if vim.startswith(path, prefix) then
      local recent = 2 ^ (-math.max(0, time_s - entry.time_s) / day_s)
      local frequent = math.min(1, math.log(1 + decayed(entry, time_s)) / math.log(1 + often))
      bonuses[path:sub(#prefix + 1)] = most_points_for_recent * recent + most_points_for_often * frequent
    end
  end
  return bonuses
end

function M.setup()
  local group = vim.api.nvim_create_augroup("file_usage", {})
  vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function(event)
      local path = vim.api.nvim_buf_get_name(event.buf)
      if vim.bo[event.buf].buftype == "" and vim.startswith(path, "/") and not path:find("/.git/", 1, true) then
        M.visit(path, os.time())
      end
    end,
  })
  vim.api.nvim_create_autocmd("VimLeavePre", { group = group, callback = M.save })
end

return M
