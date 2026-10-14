local api = vim.api
local shells = require("ui.terminal.shells")
local M = {}

function M.parse(sequence)
  local title, body = sequence:match("^\27%]777;notify;([^;]*);?(.*)$")
  if title then
    return body ~= "" and body or title, body ~= "" and title or ""
  end
  body = sequence:match("^\27%]9;(.+)$")
  local command = body and (body .. ";"):match("^(%d+);")
  if body and not (command and tonumber(command) <= 12) then
    return body, ""
  end
end

local function on_request(args)
  local text, source = M.parse(args.data.sequence)
  if not text or text == "" then
    return
  end
  api.nvim_ui_send(args.data.sequence .. (args.data.terminator or "\27\\"))
  if vim.fn.bufwinid(args.buf) ~= -1 then
    return
  end
  local id = shells.registered_id(args.buf)
  vim.schedule(function()
    if id and shells.registered_id(args.buf) then
      shells.mark_unread(args.buf)
      shells.refresh()
    end
    Snacks.notifier.notify(text, "info", {
      id = "terminal_" .. args.buf,
      icon = "●",
      title = (id and "Terminal " .. id or "Terminal") .. (source ~= "" and ": " .. source or ""),
    })
    vim.defer_fn(function()
      if vim.fn.mode() == "c" then
        vim.cmd.redraw()
      end
    end, 100)
  end)
end

function M.setup()
  api.nvim_create_autocmd("TermRequest", { callback = on_request })
end

return M
