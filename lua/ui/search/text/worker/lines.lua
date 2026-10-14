local cut = require("ui.search.text.worker.cut")
local output = require("ui.search.text.worker.output")
local text = require("text")

local M = {}

local number_columns, gap_columns = 5, 2
local narrowest_place, widest_place, place_share = 24, 52, 0.36

local function painted(parts, colors)
  local pieces = {}
  for index, part in ipairs(parts) do
    pieces[index] = part.matched and colors.match .. part.text .. colors.reset or part.text
  end
  return table.concat(pieces)
end

local function shown_folder(path, columns)
  local folder = vim.fs.dirname(path)
  return (folder == "." or columns < 4) and "" or cut.last_columns(folder, columns)
end

local function heading(file, style)
  local colors, name = style.colors, vim.fs.basename(file.path)
  local count = #file.raw_lines .. (file.more and "+" or "")
  local folder = shown_folder(file.path, style.columns - text.width(name) - #count - 4 * gap_columns)
  return ("%s%s%s%s  %s%s  %s%s"):format(
    style.icon(file.path), colors.name, name, colors.reset, colors.muted, folder, count, colors.reset
  )
end

local function place(file, line, colors, columns)
  local number = ":" .. line.number
  local name = cut.last_columns(vim.fs.basename(file.path), columns - #number)
  local folder = shown_folder(file.path, columns - text.width(name .. number) - 1)
  local padding = (" "):rep(columns - text.width(name .. number .. folder) - 1)
  return ("%s%s%s%s%s %s%s%s"):format(
    colors.name, name, colors.reset, colors.muted, number, folder, colors.reset, padding
  )
end

local function hidden_place(file, line)
  return ("%s%s:%d:%d:"):format(file.entry_prefix or "", file.path, line.number, line.column)
end

local function number_and_code(line, style, keeps_indent)
  local colors = style.colors
  local code = cut.around_match(line.parts, style.columns - number_columns - gap_columns, keeps_indent)
  return ("%s%" .. number_columns .. "d%s \t%s"):format(colors.muted, line.number, colors.reset, painted(code, colors))
end

local function place_and_code(file, line, style)
  local place_columns = math.floor(style.columns * place_share)
  place_columns = math.max(narrowest_place, math.min(widest_place, place_columns))
  local code = cut.around_match(line.parts, style.columns - place_columns - 2 * gap_columns)
  return ("%s%s \t%s"):format(
    style.icon(file.path), place(file, line, style.colors, place_columns), painted(code, style.colors)
  )
end

local layouts = {
  grouped = function(file, line, style, is_first)
    return (is_first and heading(file, style) .. "\n" or "") .. number_and_code(line, style)
  end,
  single = place_and_code,
  one_file = function(_, line, style)
    return number_and_code(line, style, true)
  end,
}

function M.format(file, style)
  local entries = {}
  for index, raw_line in ipairs(file.raw_lines) do
    local line = output.parse_line(raw_line)
    entries[index] = hidden_place(file, line) .. "\t" .. layouts[style.layout](file, line, style, index == 1)
  end
  return entries
end

return M
