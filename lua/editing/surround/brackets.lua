local api, fn = vim.api, vim.fn
local literal = require("editing.literal")
local innermost = require("editing.surround.innermost")
local range = require("editing.range")
local M = {}

local search_timeout_ms = 300
local closer_patterns = { ["<"] = "\\%(-\\|=\\)\\@1<!>" }

local function cursor_position()
  local line, col = unpack(api.nvim_win_get_cursor(0))
  return line - 1, col
end

local function literal_id()
  local found = literal.at(cursor_position())
  return found and found.id
end

local function outside_literal(wanted_id)
  return function()
    return literal_id() ~= wanted_id and 1 or 0
  end
end

local function character_at(place)
  local line, column = unpack(place)
  return range.on_row(line - 1, column - 1, column)
end

local function search(opener, closer, skips)
  local opener_pattern, closer_pattern = "\\V" .. opener, closer_patterns[opener] or "\\V" .. closer
  local view = fn.winsaveview()
  local accepts_cursor = vim.startswith(api.nvim_get_current_line():sub(view.col + 1), opener)
  local function find(flags)
    return fn.searchpairpos(opener_pattern, "", closer_pattern, flags, skips, 0, search_timeout_ms)
  end
  local start = find(accepts_cursor and "bcW" or "bW")
  local stop = start[1] > 0 and find("W") or start
  fn.winrestview(view)
  if stop[1] > 0 then
    return { open = character_at(start), close = character_at(stop) }
  end
end

local function nearest(texts, skips)
  local found = {}
  for _, text in ipairs(texts) do
    found[#found + 1] = search(text.open, text.close, skips)
  end
  return innermost(found)
end

function M.find(texts)
  local around_cursor = literal_id()
  return around_cursor and nearest(texts, outside_literal(around_cursor)) or nearest(texts, outside_literal(nil))
end

return M
