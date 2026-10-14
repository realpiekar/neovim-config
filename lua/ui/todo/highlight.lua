local big_files = require("big_files")
local marker = require("ui.todo.marker")

local api = vim.api
local M = {}

local namespace = api.nvim_create_namespace("todo_marker")
local file_buffers = { [""] = true, nowrite = true }

local function highlight_rows(_, _, buf, first, _, last, last_column)
  local filetype = vim.bo[buf].filetype
  local rows = api.nvim_buf_get_lines(buf, first, last_column > 0 and last + 1 or last, false)
  for index, line in ipairs(rows) do
    local found = marker.find(line, filetype)
    if found then
      api.nvim_buf_set_extmark(buf, namespace, first + index - 1, found.column - 1, {
        end_col = found.column - 1 + #found.kind,
        hl_group = marker.group(found.kind),
        priority = 150,
        ephemeral = true,
      })
    end
  end
end

function M.setup()
  api.nvim_set_decoration_provider(namespace, {
    on_win = function(_, _, buf)
      return file_buffers[vim.bo[buf].buftype] ~= nil and not big_files.is_big(buf)
    end,
    on_range = highlight_rows,
  })
end

return M
