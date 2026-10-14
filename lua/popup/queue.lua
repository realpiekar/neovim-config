local api, fn = vim.api, vim.fn
local M = { on_all_closed = function() end }

local waiting = {}
local active

local function show(entry)
  active = entry
  local ok, problem = pcall(entry.show)
  if not ok then
    M.finished()
    error(problem, 0)
  end
end

local function show_next()
  if active then
    return
  elseif waiting[1] then
    show(table.remove(waiting, 1))
  else
    M.on_all_closed()
  end
end

function M.close_active()
  if active and active.close then
    active.close()
  end
end

function M.open(entry)
  if fn.mode() == "c" then
    api.nvim_create_autocmd("CmdlineLeave", {
      once = true,
      callback = vim.schedule_wrap(function()
        M.open(entry)
      end),
    })
  elseif active and active.waits_for_answer then
    waiting[#waiting + 1] = entry
  else
    M.close_active()
    show(entry)
  end
end

function M.finished()
  active = nil
  vim.schedule(show_next)
end

return M
