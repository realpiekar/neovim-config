local line_links = require("diff.algorithm.line_links")
local M = {}

local max_cells = 5000000

local function add_hunk(hunks, old_first, old_count, new_first, new_count)
  if old_count > 0 or new_count > 0 then
    hunks[#hunks + 1] = {
      old_count == 0 and old_first - 1 or old_first, old_count, new_count == 0 and new_first - 1 or new_first, new_count,
    }
  end
end

local function longest_free(text, first, last)
  local best_first, best_last = first, first - 1
  local free_first = first
  for row = first, last do
    if text.skipped[row] then
      free_first = row + 1
    elseif row - free_first > best_last - best_first then
      best_first, best_last = free_first, row
    end
  end
  for row = best_first, best_last do
    if text.lines[row]:find("%S") then
      return best_first, best_last
    end
  end
end

local function add_unlinked(hunks, texts, old_rows, new_rows)
  local old_first, old_last, new_first, new_last = old_rows.first, old_rows.last, new_rows.first, new_rows.last
  if old_first > old_last or new_first > new_last then
    return add_hunk(hunks, old_first, old_last - old_first + 1, new_first, new_last - new_first + 1)
  end
  local old_from, old_to = longest_free(texts.old, old_first, old_last)
  local new_from, new_to = longest_free(texts.new, new_first, new_last)
  if not old_from or not new_from then
    add_hunk(hunks, old_first, old_last - old_first + 1, new_first, 0)
    add_hunk(hunks, old_last + 1, 0, new_first, new_last - new_first + 1)
  else
    add_hunk(hunks, old_first, old_from - old_first, new_first, 0)
    add_hunk(hunks, old_from, 0, new_first, new_from - new_first)
    add_hunk(hunks, old_from, old_to - old_from + 1, new_from, new_to - new_from + 1)
    add_hunk(hunks, old_to + 1, old_last - old_to, new_to + 1, 0)
    add_hunk(hunks, old_last + 1, 0, new_to + 1, new_last - new_to)
  end
end

local function add_spacing(hunks, texts, link, count)
  local hunk, only_blank
  for offset = 0, count - 1 do
    local old_row, new_row = link.old + offset, link.new + offset
    local old_line = texts.old.lines[old_row]
    if old_line ~= texts.new.lines[new_row] then
      if hunk and only_blank then
        hunk[2] = old_row - hunk[1] + 1
        hunk[4] = hunk[2]
      else
        hunk = { old_row, 1, new_row, 1, "spacing" }
        hunks[#hunks + 1] = hunk
      end
      only_blank = true
    elseif old_line:find("%S") then
      only_blank = false
    end
  end
end

local function hunks_of(links, texts, ignore_spacing)
  local hunks, first_equal = {}, 1
  local old_first, new_first = 1, 1
  local function add_before(index, old_row, new_row)
    if not ignore_spacing and index > first_equal then
      add_spacing(hunks, texts, links[first_equal], index - first_equal)
    end
    first_equal = index
    add_unlinked(hunks, texts, { first = old_first, last = old_row - 1 }, { first = new_first, last = new_row - 1 })
  end
  for index, link in ipairs(links) do
    if link.old > old_first or link.new > new_first or link.words then
      add_before(index, link.old, link.new)
    end
    if link.words then
      hunks[#hunks + 1] = { link.old, link.old_count, link.new, link.new_count, words = link.words, share = link.share }
      first_equal = index + 1
    end
    old_first, new_first = link.old + link.old_count, link.new + link.new_count
  end
  add_before(#links + 1, #texts.old.lines + 1, #texts.new.lines + 1)
  return hunks
end

function M.find(old, new, moved, ignore_spacing, budget)
  local texts = {
    old = { lines = old, skipped = moved and moved.old or {} },
    new = { lines = new, skipped = moved and moved.new or {} },
  }
  local links = line_links.find(texts, budget or { cells = max_cells })
  return hunks_of(links, texts, ignore_spacing)
end

return M
