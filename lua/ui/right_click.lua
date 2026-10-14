local api, fn = vim.api, vim.fn
local popup = require("popup")
local selection = require("editing.selection")
local M = {}

local function use_only_own_menu()
  pcall(api.nvim_del_augroup_by_name, "nvim.popupmenu")
  vim.cmd("silent! aunmenu PopUp")
end

local function put_cursor(pointer)
  if selection.is_active() then
    vim.cmd("normal! \27")
  end
  api.nvim_set_current_win(pointer.winid)
  api.nvim_win_set_cursor(pointer.winid, { pointer.line, math.max(pointer.column - 1, 0) })
end

local function is_in_selection(pointer)
  return pointer.winid == api.nvim_get_current_win() and selection.contains(pointer.line, pointer.column)
end

local function to_menu_items(entries, leave_typing)
  return vim.tbl_map(function(entry)
    return entry == "-" and entry or {
      label = entry.label,
      action = function()
        api.nvim_feedkeys(vim.keycode(leave_typing .. entry.command), "m", false)
      end,
    }
  end, entries)
end

local function open_menu()
  local pointer = fn.getmousepos()
  if pointer.line == 0 or fn.getcmdwintype() ~= "" then
    return api.nvim_feedkeys(vim.keycode("<RightMouse>"), "n", false)
  end
  if not is_in_selection(pointer) then
    put_cursor(pointer)
  end
  local leave_typing = vim.bo.buftype == "terminal" and fn.mode() == "n" and "<C-\\><C-n>" or ""
  popup.menu(to_menu_items(M.entries(fn.mode()), leave_typing), { at = "mouse", resumes_mode = true })
end

function M.open_unless_program_takes_click()
  local left = api.nvim_create_autocmd("ModeChanged", {
    pattern = "t:nt", once = true, callback = vim.schedule_wrap(open_menu),
  })
  vim.schedule(function()
    pcall(api.nvim_del_autocmd, left)
  end)
end

function M.setup(entries)
  M.entries = entries
  use_only_own_menu()
  vim.keymap.set({ "n", "x", "i" }, "<RightMouse>", open_menu, { desc = "Menu" })
  vim.keymap.set({ "n", "x", "i" }, "<2-RightMouse>", open_menu, { desc = "Menu" })
end

return M
