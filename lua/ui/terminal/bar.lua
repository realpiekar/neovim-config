local tab_bar = require("ui.tab_bar")
local M = {}

local function area(handler, id, text)
  return ("%%%s@%s@%s%%X"):format(id, handler, text)
end

local function tab_label(tab, active, handlers)
  local name = (" %d %s%s "):format(tab.id, tab.name, tab.unread and " ●" or "")
  local select = area(handlers .. "click_tab", tab.id, (name:gsub("%%", "%%%%")))
  local close = area(handlers .. "click_close", tab.id, "× ")
  return {
    width = vim.api.nvim_strwidth(name) + 2,
    text = ("%%#%s#"):format(active and "TabLineSel" or "TabLine") .. select .. close,
  }
end

local function button(handler, id, text)
  return "%#TabLine#" .. area(handler, id, " " .. text .. " ")
end

function M.winbar(tabs, buf, columns, handlers)
  local labels, active, total = {}, 1, 0
  for index, tab in ipairs(tabs) do
    active = tab.buf == buf and index or active
    labels[index] = tab_label(tab, tab.buf == buf, handlers)
    total = total + labels[index].width
  end
  local parts = {}
  if #labels > 0 then
    local width = columns - 3
    local first, final = tab_bar.visible(labels, active, total <= width and width or width - 6)
    if first > 1 then
      parts[#parts + 1] = button(handlers .. "click_marker", tabs[first - 1].id, "‹")
    end
    for index = first, final do
      parts[#parts + 1] = labels[index].text
    end
    if final < #labels then
      parts[#parts + 1] = button(handlers .. "click_marker", tabs[final + 1].id, "›")
    end
  end
  parts[#parts + 1] = button(handlers .. "click_new", 0, "+")
  parts[#parts + 1] = "%#TabLineFill#" .. area(handlers .. "click_bar", "", "%=")
  return table.concat(parts)
end

function M.item(tabs, handlers)
  local waiting = vim.iter(tabs):any(function(tab)
    return tab.unread
  end)
  local count = #tabs > 0 and (" (%d)"):format(#tabs) or ""
  return { text = " " .. (waiting and "● " or "") .. "Terminal" .. count .. " ", click = handlers .. "click_toggle" }
end

return M
