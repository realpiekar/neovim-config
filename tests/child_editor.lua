local M = {}
local Editor = {}
Editor.__index = Editor
local longest_wait_ms = 5000
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2))))

function M.open(options)
  local command = {
    vim.v.progpath, "--clean", "--embed", "--headless", "-i", options.state .. "/main.shada",
    "--cmd", "set runtimepath^=" .. root,
    "--cmd", "set noswapfile shada='100 lines=30 columns=80",
    "--cmd", "lua " .. options.setup,
  }
  vim.list_extend(command, options.arguments or {})
  local channel = vim.fn.jobstart(command, {
    rpc = true, cwd = options.directory, env = { XDG_STATE_HOME = options.state, TMPDIR = options.temporary_folder },
  })
  local editor = setmetatable({ channel = channel }, Editor)
  editor:settle()
  return editor
end

function Editor:run(code, ...)
  return vim.rpcrequest(self.channel, "nvim_exec_lua", code, { ... })
end

function Editor:settle()
  vim.rpcrequest(self.channel, "nvim_eval", "1")
end

function Editor:type(keys)
  vim.rpcrequest(self.channel, "nvim_input", keys)
  self:settle()
end

function Editor:mouse(button, action, row, column)
  vim.rpcrequest(self.channel, "nvim_input_mouse", button, action, "", 0, row - 1, column - 1)
end

function Editor:view()
  return self:run([[
    local top = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1].topline
    return { top = top, line = vim.fn.line(".") }
  ]])
end

function Editor:type_last(keys)
  vim.rpcnotify(self.channel, "nvim_input", keys)
end

function Editor:click(button, row, column)
  self:mouse(button, "press", row, column)
  self:mouse(button, "release", row, column)
end

function Editor:mode()
  return vim.rpcrequest(self.channel, "nvim_get_mode").mode
end

function Editor:lines()
  return vim.rpcrequest(self.channel, "nvim_buf_get_lines", 0, 0, -1, false)
end

function Editor:screen()
  return self:run([[
    vim.cmd.redraw()
    local rows = {}
    for row = 1, vim.o.lines do
      local cells = {}
      for column = 1, vim.o.columns do
        cells[column] = vim.fn.screenstring(row, column)
      end
      rows[row] = table.concat(cells)
    end
    return table.concat(rows, "\n")
  ]])
end

function Editor:wait_for(what, condition)
  assert(vim.wait(longest_wait_ms, condition, 10), "no " .. what)
end

function Editor:wait_for_text(text)
  self:wait_for(text, function()
    return self:screen():find(text, 1, true) ~= nil
  end)
end

function Editor:wait_for_mode(mode)
  local seen
  vim.wait(longest_wait_ms, function()
    seen = self:mode()
    return seen == mode
  end, 10)
  assert(seen == mode, ("mode %s instead of %s"):format(seen, mode))
end

function Editor:close()
  vim.rpcnotify(self.channel, "nvim_command", "qall!")
  if vim.fn.jobwait({ self.channel }, 10000)[1] < 0 then
    vim.fn.jobstop(self.channel)
    error("nvim did not stop")
  end
end

function M.with_screen(lines, action)
  local state = vim.fn.tempname()
  vim.fn.mkdir(state, "p")
  local editor = M.open({ state = state, setup = "" })
  vim.rpcrequest(editor.channel, "nvim_ui_attach", 100, 30, {})
  vim.rpcrequest(editor.channel, "nvim_buf_set_lines", 0, 0, -1, false, lines)
  editor:run("vim.bo.modified = false")
  local ok, problem = xpcall(action, debug.traceback, editor)
  vim.fn.jobstop(editor.channel)
  assert(ok, problem)
end

return M
