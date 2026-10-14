local align = require("diff.algorithm.align")
local closing_links = require("diff.algorithm.closing_links")
local squeeze = require("diff.algorithm.tokens").squeeze
local M = {}

local max_joined_gap = 3
local max_joined_lines = 200

local function free_lines(text)
  local lines, rows = {}, {}
  for row, line in ipairs(text.lines) do
    if not text.skipped[row] then
      lines[#lines + 1] = (line:gsub("\n", "\0"))
      rows[#rows + 1] = row
    end
  end
  return #lines > 0 and table.concat(lines, "\n") .. "\n" or "", rows
end

local function changed_blocks(texts)
  local old_text, old_rows = free_lines(texts.old)
  local new_text, new_rows = free_lines(texts.new)
  local changes = vim.text.diff(old_text, new_text, {
    result_type = "indices", algorithm = "histogram", indent_heuristic = true, ignore_whitespace = true,
  })
  local blocks, i, j = {}, 1, 1
  local old_first, new_first = 1, 1
  local function add_block_before(old_row, new_row)
    if old_row > old_first or new_row > new_first then
      blocks[#blocks + 1] = {
        old = old_first, new = new_first, old_count = old_row - old_first, new_count = new_row - new_first,
      }
    end
    old_first, new_first = old_row + 1, new_row + 1
  end
  local function pass_equal(count)
    for _ = 1, count do
      add_block_before(old_rows[i], new_rows[j])
      i, j = i + 1, j + 1
    end
  end
  for _, change in ipairs(changes) do
    local old_start, old_count, new_count = change[1], change[2], change[4]
    pass_equal((old_count == 0 and old_start + 1 or old_start) - i)
    i, j = i + old_count, j + new_count
  end
  pass_equal(#old_rows - i + 1)
  add_block_before(#texts.old.lines + 1, #texts.new.lines + 1)
  return blocks
end

local function joinable(previous, block)
  local gap = block.old - previous.old - previous.old_count
  return gap <= max_joined_gap
    and (previous.old_count > 0 or block.old_count > 0) and (previous.new_count > 0 or block.new_count > 0)
    and previous.old_count + previous.new_count + block.old_count + block.new_count + gap <= max_joined_lines
end

local function join_blocks(blocks)
  local joined = {}
  for _, block in ipairs(blocks) do
    local previous = joined[#joined]
    if previous and joinable(previous, block) then
      previous.old_count = block.old + block.old_count - previous.old
      previous.new_count = block.new + block.new_count - previous.new
    else
      joined[#joined + 1] = block
    end
  end
  return joined
end

local function link_rows(links, old_first, new_first, count)
  for offset = 0, count - 1 do
    links[#links + 1] = { old = old_first + offset, new = new_first + offset, old_count = 1, new_count = 1 }
  end
end

local function same_text(texts, old_row, new_row)
  return squeeze(texts.old.lines[old_row]) == squeeze(texts.new.lines[new_row])
end

local function linkable(texts, old_row, new_row)
  return same_text(texts, old_row, new_row) and not texts.old.skipped[old_row] and not texts.new.skipped[new_row]
end

local function link_equal_edges(links, texts, old_rows, new_rows)
  local shorter = math.min(old_rows.last - old_rows.first, new_rows.last - new_rows.first) + 1
  local lead, tail = 0, 0
  while lead < shorter and linkable(texts, old_rows.first + lead, new_rows.first + lead) do
    lead = lead + 1
  end
  while lead + tail < shorter and linkable(texts, old_rows.last - tail, new_rows.last - tail) do
    tail = tail + 1
  end
  link_rows(links, old_rows.first, new_rows.first, lead)
  link_rows(links, old_rows.last - tail + 1, new_rows.last - tail + 1, tail)
end

local function add_line_numbers(words, old_offset, new_offset)
  words.offset = { old = old_offset, new = new_offset }
  for side, offset in pairs(words.offset) do
    for _, span in ipairs(words[side]) do
      span.lnum = offset + span.row
    end
  end
  for _, gap in ipairs(words.gaps or {}) do
    gap.old, gap.new = old_offset + gap[1].row, new_offset + gap[2].row
  end
end

local function only_spacing_changed(texts, link)
  if link.old_count ~= link.new_count or #link.words.old > 0 or #link.words.new > 0 then
    return false
  end
  for offset = 0, link.old_count - 1 do
    if not same_text(texts, link.old + offset, link.new + offset) then
      return false
    end
  end
  return true
end

local function link_block(links, texts, block, budget)
  local old_offset, new_offset = block.old - 1, block.new - 1
  local old_last, new_last = old_offset + block.old_count, new_offset + block.new_count
  local old_slice, new_slice = align.slice(texts.old, block.old, old_last), align.slice(texts.new, block.new, new_last)
  local groups, skipped = align.align(old_slice, new_slice, budget)
  if skipped then
    return
  end
  local old_first, new_first = block.old, block.new
  for _, group in ipairs(groups) do
    local link = {
      old = old_offset + group.old.first, new = new_offset + group.new.first,
      old_count = group.old.last - group.old.first + 1, new_count = group.new.last - group.new.first + 1,
      words = group.words, share = group.share,
    }
    link_equal_edges(links, texts, { first = old_first, last = link.old - 1 }, { first = new_first, last = link.new - 1 })
    if only_spacing_changed(texts, link) then
      link_rows(links, link.old, link.new, link.old_count)
    else
      add_line_numbers(link.words, old_offset, new_offset)
      links[#links + 1] = link
    end
    old_first, new_first = link.old + link.old_count, link.new + link.new_count
  end
  link_equal_edges(links, texts, { first = old_first, last = old_last }, { first = new_first, last = new_last })
end

function M.find(texts, budget)
  local links = {}
  local old_first, new_first = 1, 1
  for _, block in ipairs(join_blocks(changed_blocks(texts))) do
    link_rows(links, old_first, new_first, block.old - old_first)
    if block.old_count > 0 and block.new_count > 0 then
      link_block(links, texts, block, budget)
    end
    old_first, new_first = block.old + block.old_count, block.new + block.new_count
  end
  link_rows(links, old_first, new_first, #texts.old.lines - old_first + 1)
  return closing_links.settle(links, texts)
end

return M
