local api = vim.api
local words = require("text")
local M = {}

function M.text(text, width, group, bar)
  return { { "  " .. words.pad(text, width) .. " ", group }, { bar or " ", "PopupScrollbar" } }
end

local function button_text(button)
  return "  " .. button.label .. "  "
end

local function button_group(popup, button)
  if button.disabled then
    return "PopupButtonDisabled"
  end
  return "PopupButton" .. (button.danger and "Danger" or "") .. (button == popup.focus and "Focus" or "")
    .. (button == popup.hovered and "Hover" or "")
end

function M.buttons_width(buttons)
  local width = 2 * (#buttons - 1)
  for _, button in ipairs(buttons) do
    width = width + api.nvim_strwidth(button_text(button))
  end
  return width
end

function M.split_buttons(buttons, width)
  local lines = { {} }
  for _, button in ipairs(buttons) do
    local line = lines[#lines]
    if #line > 0 and M.buttons_width(vim.list_extend({ button }, line)) > width then
      line = {}
      lines[#lines + 1] = line
    end
    line[#line + 1] = button
  end
  return lines
end

function M.buttons(popup, buttons, width)
  local row = { { (" "):rep(width + 2 - M.buttons_width(buttons)), "PopupDialog" } }
  for index, button in ipairs(buttons) do
    if index > 1 then
      row[#row + 1] = { "  ", "PopupDialog" }
    end
    row[#row + 1] = { button_text(button), button_group(popup, button), button }
  end
  row[#row + 1] = { "  ", "PopupDialog" }
  return row
end

return M
