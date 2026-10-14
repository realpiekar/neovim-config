local api = vim.api
local M = {}

local namespace = api.nvim_create_namespace("replace_rejected")
local line_priority, text_priority = 1010, 1011
local looks = { before = "ReviewRejectedLine", after = { "ReviewRejectedLine", "ReviewRejected" } }

local function rows_without_kept_changes(file, side)
  local rows = {}
  for index, place in ipairs(file.places[side]) do
    for row = place.row, place.end_row do
      rows[row] = rows[row] ~= false and file.rejected[index] or false
    end
  end
  return rows
end

function M.paint(buf, file, side)
  api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
  for index, place in ipairs(file.places[side]) do
    if file.rejected[index] then
      api.nvim_buf_set_extmark(buf, namespace, place.row, place.column, {
        end_row = place.end_row, end_col = place.end_column, strict = false, priority = text_priority,
        hl_group = looks[side],
      })
    end
  end
  for row, is_rejected in pairs(rows_without_kept_changes(file, side)) do
    if is_rejected then
      api.nvim_buf_set_extmark(buf, namespace, row, 0, {
        end_row = row + 1, hl_group = "ReviewRejectedLine", hl_eol = true, strict = false, priority = line_priority,
        virt_text = side == "after" and { { "  rejected", "ReviewRejectedLabel" } } or nil,
      })
    end
  end
end

return M
