local api, fn = vim.api, vim.fn
local namespace = api.nvim_create_namespace("change_popup")
local M = {}
local popup_win

local function cursor()
  return { api.nvim_get_current_win(), api.nvim_get_current_buf(), api.nvim_win_get_cursor(0) }
end

local function write(buf, lines)
  local width = 0
  for row, chunks in ipairs(lines) do
    local text = table.concat(vim.tbl_map(function(chunk)
      return chunk[1]
    end, chunks))
    width = math.max(width, api.nvim_strwidth(text) + 1)
    api.nvim_buf_set_lines(buf, row - 1, row, false, { text })
    local from = 0
    for _, chunk in ipairs(chunks) do
      api.nvim_buf_set_extmark(buf, namespace, row - 1, from, { end_col = from + #chunk[1], hl_group = chunk[2] })
      from = from + #chunk[1]
    end
  end
  return width
end

function M.close()
  api.nvim_create_augroup("change_popup", {})
  if popup_win and api.nvim_win_is_valid(popup_win) then
    api.nvim_win_close(popup_win, true)
  end
  popup_win = nil
end

function M.focus()
  local open = popup_win ~= nil and api.nvim_win_is_valid(popup_win)
  if open then
    api.nvim_set_current_win(popup_win)
  end
  return open
end

local function place_beside_cursor(width, height)
  local fits_below = fn.screenrow() + height + 2 <= vim.o.lines - vim.o.cmdheight
  return {
    relative = "cursor", anchor = fits_below and "NW" or "SW", row = fits_below and 1 or 0, col = 0,
    width = width, height = height, border = "rounded",
  }
end

function M.open(lines)
  M.close()
  local buf, origin = api.nvim_create_buf(false, true), cursor()
  vim.bo[buf].bufhidden = "wipe"
  local width = write(buf, lines)
  vim.bo[buf].modifiable = false
  vim.keymap.set("n", "q", M.close, { buffer = buf, desc = "Close" })
  local place = place_beside_cursor(width, #lines)
  popup_win = api.nvim_open_win(buf, false, vim.tbl_extend("error", place, { style = "minimal" }))
  place = place_beside_cursor(width, api.nvim_win_text_height(popup_win, {}).all)
  api.nvim_win_set_config(popup_win, place)
  api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "BufEnter", "WinScrolled" }, {
    group = "change_popup",
    callback = function(args)
      local focused = api.nvim_get_current_win() == popup_win
      if not api.nvim_win_is_valid(popup_win) or not focused and not vim.deep_equal(origin, cursor()) then
        M.close()
      elseif not focused and args.event == "WinScrolled" then
        api.nvim_win_set_config(popup_win, place)
      end
    end,
  })
end

return M
