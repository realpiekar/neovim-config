local brackets = require("diff.algorithm.brackets")
local squeeze = require("diff.algorithm.tokens").squeeze
local M = {}

local links_before_change, links_after_change = 2, 3
local opposite = { old = "new", new = "old" }

local function last_row(link, side)
  return link[side] + (side == "old" and link.old_count or link.new_count) - 1
end

local function find_near_changes(links, old_lines, new_lines)
  local near, found = {}, false
  for index = 0, #links do
    local link = links[index] or { old = 0, new = 0, old_count = 1, new_count = 1 }
    local after = links[index + 1] or { old = #old_lines + 1, new = #new_lines + 1 }
    if after.old ~= link.old + link.old_count or after.new ~= link.new + link.new_count then
      for close = math.max(index - links_before_change, 1), math.min(index + links_after_change, #links) do
        near[close] = not links[close].words and old_lines[links[close].old]:find("^%s*[%])}]") ~= nil
        found = found or near[close]
      end
    end
  end
  return found and near
end

local function add_partners(partner, closing, link, side)
  local other = opposite[side]
  local last
  for row = link[other], last_row(link, other) do
    if not link.words or closing[other][row] then
      last = row
    end
  end
  for row = link[side], last_row(link, side) do
    partner[side][row] = last
  end
end

local function match_brackets(links, texts)
  local opening, closing, partner = {}, {}, { old = {}, new = {} }
  for side in pairs(opposite) do
    opening[side], closing[side] = brackets.match_rows(texts[side].lines, texts[side].skipped)
  end
  for _, link in ipairs(links) do
    add_partners(partner, closing, link, "old")
    add_partners(partner, closing, link, "new")
  end
  return { opening = opening, closing = closing, partner = partner, texts = texts }
end

local function expected_row(matched, side, row)
  local opening_row = matched.opening[side][row]
  local other_opening_row = opening_row and matched.partner[side][opening_row]
  return other_opening_row and matched.closing[opposite[side]][other_opening_row]
end

local function same_text(matched, side, row, other_row)
  return squeeze(matched.texts[side].lines[row]) == squeeze(matched.texts[opposite[side]].lines[other_row])
end

local function relink(matched, links, index, side, step)
  local link, previous, other = links[index], links[index - step], opposite[side]
  local row = expected_row(matched, side, link[side])
  if not row or (row - link[other]) * step >= 0 then
    return
  end
  local limit = previous and (step == 1 and last_row(previous, other) or previous[other])
  if (not limit or (limit - row) * step < 0) and same_text(matched, side, link[side], row) then
    link[other] = row
  end
end

local function relink_near(matched, links, near)
  for _, side in ipairs({ "old", "new" }) do
    for index = #links, 1, -1 do
      if near[index] then
        relink(matched, links, index, side, -1)
      end
    end
    for index = 1, #links do
      if near[index] then
        relink(matched, links, index, side, 1)
      end
    end
  end
end

local function add_missing(matched, links)
  local complete = {}
  local old_first, new_first = 1, 1
  local function link_gap(old_last, new_last)
    for row = old_first, new_last >= new_first and old_last or 0 do
      local other = expected_row(matched, "old", row)
      if other and other >= new_first and other <= new_last and same_text(matched, "old", row, other) then
        complete[#complete + 1] = { old = row, new = other, old_count = 1, new_count = 1 }
        new_first = other + 1
      end
    end
  end
  for _, link in ipairs(links) do
    link_gap(link.old - 1, link.new - 1)
    complete[#complete + 1] = link
    old_first, new_first = link.old + link.old_count, link.new + link.new_count
  end
  link_gap(#matched.texts.old.lines, #matched.texts.new.lines)
  return complete
end

function M.settle(links, texts)
  local near = find_near_changes(links, texts.old.lines, texts.new.lines)
  if not near then
    return links
  end
  local matched = match_brackets(links, texts)
  relink_near(matched, links, near)
  return add_missing(matched, links)
end

return M
