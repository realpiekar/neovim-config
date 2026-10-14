local api, fn = vim.api, vim.fn
local M = {}

local function first_marker(path)
  local file = io.open(path, "rb")
  if not file then
    return
  end
  local number, found = 0, nil
  for line in file:lines() do
    number = number + 1
    if vim.startswith(line, "<<<<<<< ") then
      found = number
      break
    end
  end
  file:close()
  return found
end

function M.with_conflicts(host, action)
  host.repo:changes(host.repo.root, function(files)
    local paths = {}
    for _, file in ipairs(files or {}) do
      if file.conflict then
        paths[#paths + 1] = file.path
      end
    end
    if #paths == 0 then
      return host:say("No conflicts left")
    end
    action(paths)
  end)
end

function M.open_conflicts(host)
  host:with_conflicts(function(paths)
    local items = {}
    for index, path in ipairs(paths) do
      local file = host.repo.root .. "/" .. path
      local row = first_marker(file)
      local text = row and "conflict" or "changed on one side, deleted on the other"
      items[index] = { filename = file, lnum = row or 1, text = text }
    end
    vim.cmd.tabnew()
    host:return_after(api.nvim_get_current_tabpage())
    vim.cmd.tcd(fn.fnameescape(host.repo.root))
    vim.t.tab_title = "Conflicts: " .. vim.fs.basename(host.repo.root)
    fn.setqflist({}, " ", { title = "Conflicts", items = items })
    vim.cmd.cfirst()
    if #items > 1 then
      vim.cmd("botright copen " .. math.min(#items + 1, 8) .. " | wincmd p")
    end
  end)
end

return M
