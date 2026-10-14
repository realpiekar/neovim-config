local api, fn = vim.api, vim.fn
local edit = require("editing.surround.edit")
local kinds = require("editing.surround.kinds")
local parts = require("editing.surround.parts")
local selection = require("editing.selection")
local M = {}

local repeat_action = "v:lua.require'editing.surround'.repeat_action"
local wrap_motion = "v:lua.require'editing.surround'.wrap_motion"

local function warn(message)
  vim.notify(message, vim.log.levels.WARN)
end

local function read_key()
  local ok, key = pcall(fn.getcharstr)
  local is_cancelled = not ok or key == vim.keycode("<Esc>") or key == vim.keycode("<C-c>")
  return not is_cancelled and key or nil
end

local function read_text()
  local key = read_key()
  local surrounding = kinds[key or ""] or {}
  if surrounding.ask_text then
    return surrounding.ask_text()
  elseif key and not surrounding.text then
    warn("Cannot surround with " .. fn.keytrans(key))
  end
  return surrounding.text
end

local function repeat_with_dot(action)
  M.repeat_action = function(motion_type)
    if not selection.reject_locked_buffer() then
      action(motion_type)
    end
  end
  vim.go.operatorfunc = repeat_action
end

local function wrap_parts(found, text)
  for _, part in vim.iter(found):enumerate():rev() do
    edit.wrap(part, text)
  end
  if found[1] then
    api.nvim_win_set_cursor(0, { found[1].row + 1, found[1].col + #text.open })
  end
end

function M.wrap_motion(motion_type)
  local text = read_text()
  repeat_with_dot(function(repeated_type)
    if text then
      wrap_parts(vim.tbl_map(parts.without_trailing_space, parts.of_operator(repeated_type)), text)
    end
  end)
  M.repeat_action(motion_type)
end

local function wrap_selection()
  local text = read_text()
  if text then
    repeat_with_dot(function(motion_type)
      wrap_parts(parts.of_operator(motion_type), text)
    end)
    vim.cmd("normal! g@")
  end
end

local function replace_surrounding(key, text)
  local surrounding = kinds[key]
  if not surrounding then
    return warn("Unknown surrounding " .. fn.keytrans(key))
  end
  repeat_with_dot(function()
    local pair = surrounding.find()
    if pair then
      edit.replace(pair, text)
    else
      warn("No surrounding " .. surrounding.name)
    end
  end)
  vim.cmd("normal! g@l")
end

local function delete_surrounding()
  local key = read_key()
  if key then
    replace_surrounding(key, { open = "", close = "" })
  end
end

local function change_surrounding()
  local key = read_key()
  local text = key and read_text()
  if text then
    replace_surrounding(key, text)
  end
end

local function restore_when_cancelled(operatorfunc)
  api.nvim_create_autocmd("ModeChanged", {
    group = api.nvim_create_augroup("surround_motion", {}),
    pattern = "no*:n",
    once = true,
    callback = vim.schedule_wrap(function()
      if vim.go.operatorfunc == wrap_motion then
        vim.go.operatorfunc = operatorfunc
      end
    end),
  })
end

local function start_wrapping()
  restore_when_cancelled(vim.go.operatorfunc)
  vim.go.operatorfunc = wrap_motion
  return "g@"
end

function M.setup()
  vim.keymap.set("x", "gs", wrap_selection, { desc = "Surround Selection" })
  vim.keymap.set("n", "gsa", start_wrapping, { expr = true, desc = "Surround Motion" })
  vim.keymap.set("n", "gsd", delete_surrounding, { desc = "Delete Surrounding" })
  vim.keymap.set("n", "gsc", change_surrounding, { desc = "Change Surrounding" })
end

return M
