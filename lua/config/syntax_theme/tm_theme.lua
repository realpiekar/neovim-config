local M = {}

local font_styles = { "bold", "italic", "underline" }

local function hex(color)
  return color and ("#%06x"):format(color)
end

local function entry(scope, settings)
  local lines = { "<dict>" }
  if scope then
    vim.list_extend(lines, { "<key>scope</key>", "<string>" .. scope .. "</string>" })
  end
  table.insert(lines, "<key>settings</key><dict>")
  for _, key in ipairs({ "foreground", "background", "fontStyle" }) do
    if settings[key] then
      vim.list_extend(lines, { "<key>" .. key .. "</key>", "<string>" .. settings[key] .. "</string>" })
    end
  end
  vim.list_extend(lines, { "</dict>", "</dict>" })
  return table.concat(lines, "\n")
end

local function first_styled(groups)
  for _, group in ipairs(groups) do
    local highlight = vim.api.nvim_get_hl(0, { name = group, link = false })
    if highlight.fg or highlight.bold or highlight.italic or highlight.underline then
      return highlight
    end
  end
end

local function scope_entry(scope, highlight)
  local styles = vim.tbl_filter(function(style)
    return highlight[style]
  end, font_styles)
  return entry(scope, { foreground = hex(highlight.fg), fontStyle = table.concat(styles, " ") })
end

function M.render(name, scopes)
  local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
  local entries = { entry(nil, { foreground = hex(normal.fg), background = hex(normal.bg) }) }
  for _, item in ipairs(scopes) do
    local highlight = first_styled(vim.list_slice(item, 2))
    if highlight then
      table.insert(entries, scope_entry(item[1], highlight))
    end
  end
  return table.concat({
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">',
    '<plist version="1.0"><dict>',
    "<key>name</key><string>" .. name .. "</string>",
    "<key>settings</key><array>",
    table.concat(entries, "\n"),
    "</array></dict></plist>",
    "",
  }, "\n")
end

return M
