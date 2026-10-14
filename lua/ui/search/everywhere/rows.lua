local search_hints = require("ui.search.hints")
local M = {}

local reset = "\27[0m"
local separator, entry_separator = "  ", "\u{2002}"

function M.palette()
  require("fzf-lua.devicons").load({ plugin = 1, icon_padding = "" })
  return search_hints.colors({ match = "FzfLuaFzfMatch", alert = "DiagnosticWarn" })
end

function M.paint(text, color)
  return text == "" and "" or color .. text .. reset
end

function M.highlight(text, marks, offset, color, palette)
  local pieces, piece, piece_matches = {}, {}, false
  local function close()
    if #piece > 0 then
      table.insert(pieces, M.paint(table.concat(piece), piece_matches and palette.match or color))
    end
    piece = {}
  end
  for at, character in text:gmatch("()([%z\1-\127\194-\244][\128-\191]*)") do
    local matches = marks[at + offset] == true
    if matches ~= piece_matches then
      close()
      piece_matches = matches
    end
    table.insert(piece, character)
  end
  close()
  return table.concat(pieces)
end

local function icon(path)
  local symbol, color = require("fzf-lua.devicons").get_devicon(path)
  return color and require("fzf-lua.utils").ansi_from_rgb(color, symbol) or symbol
end

function M.shown_path(path, cwd)
  return vim.fs.relpath(cwd, path) or vim.fn.fnamemodify(path, ":~")
end

function M.file(item, palette)
  local first = #item.path - #item.path:match("[^/]*$") + 1
  local name = M.highlight(item.path:sub(first), item.marks, first - 1, "", palette)
  local folder = M.highlight(item.path:sub(1, math.max(0, first - 2)), item.marks, 0, palette.muted, palette)
  local parts = { icon(item.path) .. " " .. name }
  if item.note then
    table.insert(parts, item.note)
  end
  if folder ~= "" then
    table.insert(parts, folder)
  end
  return item.entry .. "\t" .. table.concat(parts, separator)
end

function M.buffer_entry(buf, path, line, column)
  return ("[%d]%s%s:%d:%d:"):format(buf, entry_separator, path, line, column)
end

function M.entry(row)
  return (row:match("^[^\t]*"))
end

return M
