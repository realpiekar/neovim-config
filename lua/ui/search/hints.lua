local M = {}

local color_groups = { muted = "FzfLuaHeaderText", on = "Substitute", key = "FzfLuaHeaderBind" }
local separator = "  "

local function color_code(group)
  local _, code = require("fzf-lua.utils").ansi_from_hl(group, " ")
  return code or ""
end

function M.colors(other_groups)
  local colors = vim.tbl_map(color_code, vim.tbl_extend("error", color_groups, other_groups))
  colors.reset = "\27[0m"
  return colors
end

function M.line(hints, colors)
  return table.concat(vim.tbl_map(function(hint)
    local label = hint.on and colors.on .. " " .. hint.label .. " " or colors.muted .. hint.label
    return ("%s%s%s %s%s"):format(colors.key, hint.key, colors.reset, label, colors.reset)
  end, hints), separator)
end

return M
