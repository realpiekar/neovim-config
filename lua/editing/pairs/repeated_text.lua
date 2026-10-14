local api, fn = vim.api, vim.fn
local M = {}

local namespace = api.nvim_create_namespace("repeated_text")
local insertion_id = 1
local typed_enter, recorded_enter, escape, literal_prefix = "\r", "\n", "\27", "\22"
local enter_opens_blocks, has_new_block = false, false
local previous_key

function M.is_in_macro()
  return fn.reg_executing() ~= "" or fn.reg_recording() ~= ""
end

local function has_text_until(row, col)
  local cursor = api.nvim_win_get_cursor(0)
  if cursor[1] > row or cursor[1] == row and cursor[2] >= col then
    return false
  end
  local text = api.nvim_buf_get_text(0, cursor[1] - 1, cursor[2], row - 1, col, {})
  return table.concat(text):find("%S") ~= nil
end

local function move_behind_closed_brackets()
  local insertion = api.nvim_buf_get_extmark_by_id(0, namespace, insertion_id, { details = true })[3]
  if not insertion or not has_text_until(insertion.end_row + 1, insertion.end_col) then
    return
  end
  if api.nvim_get_current_line():find("^%s+$") then
    api.nvim_set_current_line("")
  end
  api.nvim_win_set_cursor(0, { insertion.end_row + 1, insertion.end_col })
end

local function prepare_repeated_key(key, open_block)
  if previous_key == escape then
    move_behind_closed_brackets()
  end
  if key == recorded_enter and enter_opens_blocks then
    has_new_block = open_block()
  end
end

local function watch_keys(open_block, indent_new_line)
  return function(key, typed)
    if fn.mode() ~= "i" then
      return
    end
    if has_new_block then
      indent_new_line()
      has_new_block = false
    end
    if key == typed_enter then
      enter_opens_blocks = not M.is_in_macro()
    elseif typed == "" then
      prepare_repeated_key(key, open_block)
    elseif key == recorded_enter then
      enter_opens_blocks = false
    end
    previous_key = previous_key ~= literal_prefix and key or nil
  end
end

local function start(watch)
  previous_key = nil
  local row, col = unpack(api.nvim_win_get_cursor(0))
  api.nvim_buf_set_extmark(0, namespace, row - 1, col, {
    id = insertion_id, end_row = row - 1, end_col = col, right_gravity = false, end_right_gravity = true,
  })
  vim.on_key(watch, namespace)
end

local function stop()
  vim.on_key(nil, namespace)
  api.nvim_buf_del_extmark(0, namespace, insertion_id)
end

function M.setup(open_block, indent_new_line)
  local group = api.nvim_create_augroup("repeated_text", {})
  local watch = watch_keys(open_block, indent_new_line)
  api.nvim_create_autocmd("InsertEnter", { group = group, callback = function()
    start(watch)
  end })
  api.nvim_create_autocmd("ModeChanged", { group = group, pattern = "[iR]*:n", callback = stop })
end

return M
