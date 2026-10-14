local text = require("text")

local M = {}

local widest_place = 0.4
local highest_window = 12

local function parse(entry, cwd)
  local hidden, shown = entry:match("^(.-:%d+:%d+:)\t(.*)$")
  if not hidden then
    return
  end
  local path, line, column = hidden:match("^(.*):(%d+):(%d+):$")
  local buf, name = path:match("^%[(%d+)%]" .. require("fzf-lua.utils").nbsp .. "(.*)$")
  local file = not buf and vim.fn.fnamemodify(vim.fs.joinpath(cwd, path), ":.") or nil
  return {
    bufnr = tonumber(buf), filename = file, module = name or path,
    lnum = tonumber(line), col = tonumber(column),
    text = shown:match("[^\t]*$"):gsub("\27%[[%d;]*m", ""),
  }
end

local function shown_places(items)
  local most_columns = math.floor(vim.o.columns * widest_place)
  local widest, places = 0, {}
  for index, item in ipairs(items) do
    places[index] = text.shorten(item.module, most_columns)
    widest = math.max(widest, text.width(places[index]))
  end
  return places, widest
end

function M.lines(info)
  local items = vim.fn.getqflist({ id = info.id, items = 1 }).items
  local places, widest = shown_places(items)
  local lines = {}
  for index = info.start_idx, info.end_idx do
    local place = text.pad(places[index], widest)
    table.insert(lines, ("%s |%5d| %s"):format(place, items[index].lnum, items[index].text))
  end
  return lines
end

function M.open(entries, cwd, title)
  local items = vim.iter(entries):map(function(entry)
    return parse(entry, cwd)
  end):totable()
  if #items == 0 then
    return
  end
  vim.fn.setqflist({}, " ", {
    items = items, title = title, quickfixtextfunc = "v:lua.require'ui.search.text.quickfix'.lines",
  })
  vim.cmd("botright copen " .. math.min(#items, highest_window))
  vim.wo[0][0].wrap = false
end

return M
