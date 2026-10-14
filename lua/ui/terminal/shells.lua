local api = vim.api
local M = { tabs = {} }
local ids = {}
local unread = {}
local timer

function M.id_of(term)
  return vim.b[term.buf].snacks_terminal.id
end

function M.list_with_programs()
  return Snacks and Snacks.terminal.list() or {}
end

function M.list()
  local list = vim.tbl_filter(function(term)
    local info = vim.b[term.buf].snacks_terminal
    return info ~= nil and info.cmd == nil
  end, M.list_with_programs())
  table.sort(list, function(a, b)
    return M.id_of(a) < M.id_of(b)
  end)
  return list
end

function M.find(id)
  for _, term in ipairs(M.list()) do
    if M.id_of(term) == id then
      return term
    end
  end
end

function M.neighbour(id)
  local before, after
  for _, term in ipairs(M.list()) do
    if M.id_of(term) < id then
      before = term
    elseif M.id_of(term) > id and not after then
      after = term
    end
  end
  return after or before
end

function M.on_screen(term)
  return term:win_valid() and term:on_current_tab()
end

function M.shown()
  for _, term in ipairs(M.list()) do
    if M.on_screen(term) then
      return term
    end
  end
end

function M.process(buf)
  local ok, pid = pcall(vim.fn.jobpid, vim.bo[buf].channel)
  if not ok or pid <= 0 then
    return "shell", false
  end
  local children = api.nvim_get_proc_children(pid)
  local proc = api.nvim_get_proc(#children > 0 and math.max(unpack(children)) or pid)
  return proc and proc.name or "shell", #children > 0
end

function M.register(buf, id)
  ids[buf] = id
end

function M.registered_id(buf)
  return ids[buf]
end

function M.forget(buf)
  ids[buf] = nil
  unread[buf] = nil
end

function M.mark_unread(buf)
  unread[buf] = true
end

function M.mark_read(buf)
  unread[buf] = nil
end

function M.refresh()
  local fresh = vim.tbl_map(function(term)
    return { id = M.id_of(term), buf = term.buf, name = (M.process(term.buf)), unread = unread[term.buf] or false }
  end, M.list())
  if not vim.deep_equal(fresh, M.tabs) then
    M.tabs = fresh
    vim.cmd.redrawstatus({ bang = true })
  end
end

function M.watch()
  M.refresh()
  if timer then
    return
  end
  timer = vim.uv.new_timer()
  timer:start(1000, 1000, vim.schedule_wrap(function()
    M.refresh()
    if timer and not M.shown() then
      timer:close()
      timer = nil
    end
  end))
end

return M
