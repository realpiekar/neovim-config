local rows = require("symbols.rows")
local M = {}

local definition_previewer

local function previewer()
  if not definition_previewer then
    definition_previewer = require("fzf-lua.previewer.builtin").buffer_or_file:extend()
    function definition_previewer:parse_entry(line, ...)
      local entry = definition_previewer.super.parse_entry(self, line, ...)
      if entry and entry.col then
        entry.end_col = entry.col + #rows.name(line)
        entry.hlgroup = "CurSearch"
      end
      return entry
    end
  end
  return definition_previewer
end

function M.place(line)
  return line:match("[^\t]*$")
end

function M.spec()
  local defaults = require("fzf-lua.config").globals.previewers.builtin
  return vim.tbl_extend("force", defaults, { _ctor = previewer })
end

return M
