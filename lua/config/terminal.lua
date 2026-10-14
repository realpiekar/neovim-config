local terminal = require("ui.terminal")
local terminal_links = require("ui.terminal_links")

local function map_file_links(args)
  vim.keymap.set("n", "gf", terminal_links.open_under_cursor, { buffer = args.buf, desc = "Open File Under Cursor" })
end

local function confirm_image_support(buf, control)
  local id = control:match("i=(%d+)")
  pcall(vim.api.nvim_chan_send, vim.bo[buf].channel, "\27_G" .. (id and ("i=" .. id) or "") .. ";OK\27\\")
end

local function forward_image(args)
  local sequence = args.data.sequence
  if sequence:sub(1, 3) ~= "\27_G" then
    return
  end
  local control = sequence:match("^\27_G([^;]*)") or ""
  if control:find("a=q", 1, true) then
    confirm_image_support(args.buf, control)
  else
    vim.api.nvim_ui_send(sequence .. (args.data.terminator or "\27\\"))
  end
end

vim.env.CLAUDE_CODE_FORCE_TERMINAL_IMAGES = "1"

vim.api.nvim_create_autocmd("TermOpen", { callback = map_file_links })
vim.keymap.set("t", "<C-LeftMouse>", terminal_links.open_under_mouse, { desc = "Open File Under Mouse" })
terminal.setup()
vim.api.nvim_create_autocmd("TermRequest", { callback = forward_image })
