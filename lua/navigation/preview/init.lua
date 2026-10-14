local definitions = require("navigation.definitions")
local disk = require("symbols.store.disk")
local extent = require("navigation.preview.extent")
local opening = require("navigation.opening")
local sources = require("navigation.syntax.source")
local window = require("navigation.preview.window")

local M = {}

local function read(origin, place)
  if place.is_here then
    return origin.source or { lines = vim.api.nvim_buf_get_lines(origin.buf, 0, -1, false) }
  end
  local source = sources.of_file(origin.root, place.path)
  local text = not source and disk.read(vim.fs.joinpath(origin.root, place.path))
  return source or text and { lines = vim.split(text, "\n", { plain = true }) }
end

local function title(place, count)
  local text = ("%s:%d"):format(place.path, place.row + 1)
  return count > 1 and ("%s, 1 of %d definitions"):format(text, count) or text
end

local function show(origin, found)
  local place = found.best[1]
  local source = read(origin, place)
  if not source then
    vim.notify("Cannot read " .. place.path, vim.log.levels.WARN)
    return
  end
  local first, last = extent.of(source, place)
  window.open({
    lines = source.lines, first = first, last = last, row = place.row, column = place.column, title = title(place, #found.all),
    language = source.language, tabstop = vim.bo.tabstop,
  }, function(row, column)
    opening.open(origin, { path = place.path, row = row, column = column, is_here = place.is_here })
  end)
end

function M.show()
  if window.focus() then
    return
  end
  local origin, found = definitions.at_cursor()
  if origin and found.best[1] then
    show(origin, found)
  else
    vim.api.nvim_feedkeys((vim.v.count > 0 and vim.v.count or "") .. "K", "n", false)
  end
end

return M
