local path = require("ui.status_line.path")
local words = require("text")
local M = {}

local dropped_before_folders = { "language", "percentage", "final_newline", "indentation", "encoding", "line_ending" }
local dropped_after_folders = { "search", "position", "selection" }
local comfortable_path_width = 30
local outer_spaces = 2

function M.width(items)
  local total = 0
  for _, item in ipairs(items) do
    total = total + words.width(item.text)
  end
  return total
end

local function drop(items, names, room)
  for _, name in ipairs(names) do
    if M.width(items) <= room then
      break
    end
    items = vim.tbl_filter(function(item)
      return item.name ~= name
    end, items)
  end
  return items
end

local function marks(shown)
  return {
    { text = shown.is_modified and "  ●" or "" },
    { text = shown.note and "  " .. shown.note or "", group = "StatusLineMuted" },
  }
end

function M.name(shown, room)
  local around = marks(shown)
  local directory, name = path.shorten(shown.directory or "", shown.name, room - M.width(around) - outer_spaces)
  return {
    { text = " " }, { text = directory, group = "StatusLineMuted" }, { text = name }, around[1], around[2], { text = " " },
  }
end

function M.fit(items, shown, room)
  room = room - M.width(marks(shown)) - outer_spaces
  local name = words.width(shown.name)
  local whole_path = words.width(shown.directory or "") + name
  items = drop(items, dropped_before_folders, room - math.min(whole_path, math.max(name, comfortable_path_width)))
  return drop(items, dropped_after_folders, room - name)
end

function M.markup(items)
  local parts = {}
  for _, item in ipairs(items) do
    if item.text ~= "" then
      local text = item.text:gsub("%%", "%%%%")
      text = item.click and "%@" .. item.click .. "@" .. text .. "%X" or text
      parts[#parts + 1] = item.group and "%$" .. item.group .. "$" .. text .. "%*" or text
    end
  end
  return table.concat(parts)
end

return M
