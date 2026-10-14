local api = vim.api
local popup = require("popup")
local shells = require("ui.terminal.shells")
local M = {}
local quit_commands = {
  quit = true, quitall = true, qall = true, wq = true, wqall = true, xit = true, exit = true, xall = true,
}
local typed
local approved = false

function M.parse(line)
  local found
  for word, bang in line:gmatch("(%a+)(!?)") do
    local name = vim.fn.fullcommand(word)
    if quit_commands[name] then
      found = found or { name = name }
      found.forced = found.forced or bang == "!"
    end
  end
  return found
end

local function cancel_quit(after)
  local tab = api.nvim_get_current_tabpage()
  local alternate = api.nvim_list_tabpages()[vim.fn.tabpagenr("#")]
  local buf = api.nvim_create_buf(false, true)
  local function go(target)
    vim.cmd("noautocmd tabnext " .. api.nvim_tabpage_get_number(target))
  end
  vim.cmd("noautocmd tab sbuffer " .. buf)
  local guard = api.nvim_get_current_tabpage()
  vim.schedule(function()
    if api.nvim_tabpage_is_valid(guard) then
      vim.cmd("noautocmd tabclose " .. api.nvim_tabpage_get_number(guard))
    end
    if alternate and api.nvim_tabpage_is_valid(alternate) then
      go(alternate)
    end
    if api.nvim_tabpage_is_valid(tab) then
      go(tab)
    end
    if api.nvim_buf_is_valid(buf) then
      api.nvim_buf_delete(buf, { force = true })
    end
    if after then
      after()
    end
  end)
end

local function cancel_and_rerun(commands)
  cancel_quit(function()
    approved = true
    for _, command in ipairs(commands) do
      local ok, err = pcall(vim.cmd, command)
      if not ok then
        vim.notify(tostring(err):gsub("^.-(E%d+:)", "%1"), vim.log.levels.ERROR)
        break
      end
    end
    approved = false
  end)
end

local function other_terminal_running()
  return vim.iter(api.nvim_list_bufs()):any(function(buf)
    return vim.bo[buf].buftype == "terminal" and not vim.b[buf].snacks_terminal
      and vim.fn.jobwait({ vim.bo[buf].channel }, 0)[1] == -1
  end)
end

local function keep_terminals_open()
  for _, term in ipairs(shells.list_with_programs()) do
    if term.augroup then
      api.nvim_clear_autocmds({ event = "ExitPre", group = term.augroup })
    end
  end
end

local function confirmed()
  local running = {}
  for _, term in ipairs(shells.list()) do
    local name, busy = shells.process(term.buf)
    if busy then
      running[#running + 1] = ("Terminal %d: %s"):format(shells.id_of(term), name)
    end
  end
  if #running == 0 then
    return true
  end
  table.insert(running, 1, "Still running:")
  return popup.wait_for_answer({
    title = "Quit Neovim?", text = running,
    buttons = { { label = "Cancel" }, { label = "Terminate and Quit", danger = true } },
  }) == 2
end

local function on_quit()
  keep_terminals_open()
  if approved or typed and typed.forced or #api.nvim_list_uis() == 0 then
    return
  end
  local command = typed and typed.name or "qall"
  local win = api.nvim_get_current_win()
  if not confirmed() then
    return cancel_quit()
  end
  local writes_all = command == "wqall" or command == "xall"
  if writes_all and #shells.list_with_programs() > 0 and not other_terminal_running() then
    cancel_and_rerun({ "wall", "qall" })
  elseif not api.nvim_win_is_valid(win) then
    cancel_and_rerun({ command })
  end
end

local function on_command_line_left()
  typed = not vim.v.event.abort and M.parse(vim.fn.getcmdline()) or nil
  if typed then
    vim.schedule(function()
      typed = nil
    end)
  end
end

function M.setup()
  api.nvim_create_autocmd("CmdlineLeave", { pattern = ":", callback = on_command_line_left })
  api.nvim_create_autocmd("ExitPre", { callback = on_quit })
  vim.keymap.set("n", "ZQ", ":<C-U>quit!<CR>", { silent = true, desc = "Quit Without Saving" })
end

return M
