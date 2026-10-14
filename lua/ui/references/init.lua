local api = vim.api
local comparison_tab = require("diff.comparison_tab")
local inserting = require("diff.window").inserting
local jump = require("ui.references.jump")
local paint = require("ui.references.paint")
local places = require("ui.references.places")
local M = {}

local delay, insert_delay = 120, 220
local timer = assert(vim.uv.new_timer())
local failed = {}

local function guarded(action)
  return function(...)
    local buf = api.nvim_get_current_buf()
    if failed[buf] then
      return
    end
    local ok, problem = pcall(action, ...)
    if not ok then
      failed[buf] = true
      vim.notify_once("Highlighting of names stopped in this buffer: " .. tostring(problem), vim.log.levels.ERROR)
      paint.clear(buf)
    end
  end
end

local function cursor_state()
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  return { win, buf, api.nvim_win_get_cursor(win), api.nvim_buf_get_changedtick(buf) }
end

local function at_line_start_of_diff()
  local win = api.nvim_get_current_win()
  return comparison_tab.shows_diff(win) and api.nvim_win_get_cursor(win)[2] <= #api.nvim_get_current_line():match("^%s*")
end

local show = guarded(function(asked)
  local buf = api.nvim_get_current_buf()
  if not vim.deep_equal(asked, cursor_state()) then
    return
  elseif paint.covers(buf, places.cursor()) or not at_line_start_of_diff() then
    paint.show(buf, (places.at_cursor()))
  end
end)

local refresh = guarded(function()
  local buf = api.nvim_get_current_buf()
  if not places.holds_code(buf) then
    return paint.clear(buf)
  elseif not paint.covers(buf, places.cursor()) then
    paint.clear(buf)
  end
  local asked = cursor_state()
  timer:start(inserting() and insert_delay or delay, 0, vim.schedule_wrap(function()
    show(asked)
  end))
end)

local follow_text = guarded(function(args)
  paint.overlay_diffs(args.buf)
  refresh()
end)

function M.setup()
  local group = api.nvim_create_augroup("references", {})
  api.nvim_create_autocmd({ "BufEnter", "CursorMoved", "CursorMovedI" }, { group = group, callback = refresh })
  api.nvim_create_autocmd("ModeChanged", { group = group, pattern = { "*:[iR]*", "[iR]*:*" }, callback = refresh })
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP" }, { group = group, callback = follow_text })
  api.nvim_create_autocmd("BufWinEnter", { group = group, callback = paint.remove_stale_overlays })
  jump.setup(group)
end

return M
