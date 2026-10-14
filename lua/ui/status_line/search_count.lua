local api, fn = vim.api, vim.fn
local big_files = require("big_files")
local time_slices = require("time_slices")
local M = {}

local lines_at_once = 200
local counted, counting
local was_highlighted = false

local function with_case(pattern)
  if pattern:find("\\[cC]") then
    return pattern
  end
  local letters = pattern:gsub("\\.", "")
  local matches_case = not vim.o.ignorecase or vim.o.smartcase and fn.tolower(letters) ~= letters
  return (matches_case and "\\C" or "\\c") .. pattern
end

local function wanted_matches(buf)
  local pattern = fn.getreg("/")
  local is_searching = vim.v.hlsearch == 1 and pattern ~= "" and not fn.mode():find("^[iR]")
  if is_searching and not big_files.is_big(buf) then
    return { buf = buf, pattern = with_case(pattern), tick = api.nvim_buf_get_changedtick(buf) }
  end
end

local function find_matches(wanted)
  local matches, last = {}, api.nvim_buf_line_count(wanted.buf)
  for first = 1, last, lines_at_once do
    local found = fn.matchbufline(wanted.buf, wanted.pattern, first, math.min(first + lines_at_once - 1, last))
    for _, match in ipairs(found) do
      matches[#matches + 1] = { match.lnum, match.byteidx, match.byteidx + math.max(#match.text, 1) }
    end
    time_slices.pause()
  end
  return matches
end

local redraw_soon = vim.schedule_wrap(function()
  vim.cmd.redrawstatus({ bang = true })
end)

local function count(wanted)
  counting = wanted
  local function is_wanted()
    return counting == wanted and api.nvim_buf_is_loaded(wanted.buf)
      and api.nvim_buf_get_changedtick(wanted.buf) == wanted.tick
  end
  vim.schedule(function()
    time_slices.run(function()
      local ok, matches = pcall(find_matches, wanted)
      return ok and matches or {}
    end, function(matches)
      counted = { wanted = wanted, matches = matches }
      redraw_soon()
    end, is_wanted)
  end)
end

local function last_match_up_to(matches, line, column)
  local low, high = 0, #matches
  while low < high do
    local middle = math.ceil((low + high) / 2)
    local match = matches[middle]
    if match[1] < line or match[1] == line and match[2] <= column then
      low = middle
    else
      high = middle - 1
    end
  end
  return low
end

local function describe(matches, line, column)
  local index = last_match_up_to(matches, line, column)
  local match = matches[index]
  local is_on_match = match and match[1] == line and column < match[3]
  local position, total = ("%d of %d"):format(index, #matches), #matches .. (#matches == 1 and " match" or " matches")
  local width = math.max(#("%d of %d"):format(#matches, #matches), #total)
  return ("%" .. width .. "s"):format(is_on_match and position or total)
end

function M.text(win, buf)
  local wanted = wanted_matches(buf)
  if not wanted then
    return
  elseif not vim.deep_equal(wanted, counting) then
    count(wanted)
  end
  local is_same_search = counted and counted.wanted.buf == buf and counted.wanted.pattern == wanted.pattern
  if is_same_search and #counted.matches > 0 then
    return describe(counted.matches, unpack(api.nvim_win_get_cursor(win)))
  end
end

local function notice_highlight_change()
  local is_highlighted = vim.v.hlsearch == 1
  if is_highlighted ~= was_highlighted then
    was_highlighted = is_highlighted
    redraw_soon()
  end
end

function M.setup()
  api.nvim_set_decoration_provider(api.nvim_create_namespace("search_count"), { on_start = notice_highlight_change })
end

return M
