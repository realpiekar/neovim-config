local wrap = require("markdown.wrap")
local M = {}

local MIN_WIDTH = 3

local function rule(text)
  return { text = text, hl = { "MarkdownRule" } }
end

local function head_cell(cell)
  return vim.tbl_map(function(span)
    local hl = vim.list_extend({ "MarkdownTableHead" }, span.hl or {})
    return { text = span.text, hl = hl, url = span.url, line = span.line }
  end, cell)
end

local function flow(cells, width)
  local flowed = { cells = {}, width = 1, data_width = 1, height = 0 }
  for i, cell in ipairs(cells) do
    local lines = wrap.wrap(cell, width)
    for _, line in ipairs(lines) do
      local used = wrap.width(line)
      flowed.width = math.max(flowed.width, used)
      flowed.data_width = i > 1 and math.max(flowed.data_width, used) or flowed.data_width
    end
    flowed.cells[i] = lines
    flowed.height = flowed.height + #lines
  end
  return flowed
end

local function read_columns(source)
  local count = math.max(1, #source.alignments, #source.header.cells)
  for _, row in ipairs(source.rows) do
    count = math.max(count, #row.cells)
  end
  local columns = {}
  for index = 1, count do
    local cells, word = { head_cell(source.header.cells[index] or {}) }, 1
    for _, row in ipairs(source.rows) do
      cells[#cells + 1] = row.cells[index] or {}
    end
    for _, cell in ipairs(cells) do
      word = math.max(word, wrap.longest_word(cell))
    end
    columns[index] = { cells = cells, word = word, natural = flow(cells, math.huge) }
  end
  return columns
end

local function sum(numbers)
  local total = 0
  for _, number in ipairs(numbers) do
    total = total + number
  end
  return total
end

local function cap(limits, floors, level)
  local widths = {}
  for i, limit in ipairs(limits) do
    widths[i] = math.min(limit, math.max(floors[i], level))
  end
  return widths
end

local function shrink(limits, floors, room)
  local low, high = 0, math.max(unpack(limits))
  while low < high do
    local middle = math.ceil((low + high) / 2)
    if sum(cap(limits, floors, middle)) <= room then
      low = middle
    else
      high = middle - 1
    end
  end
  local widths, wider = cap(limits, floors, low), cap(limits, floors, low + 1)
  local spare = room - sum(widths)
  for i = 1, #widths do
    if spare > 0 and wider[i] > widths[i] then
      widths[i] = wider[i]
      spare = spare - 1
    end
  end
  return widths
end

local function choose_widths(columns, room, width)
  local natural, data, words, narrowest = {}, {}, {}, {}
  for i, column in ipairs(columns) do
    natural[i] = column.natural.width
    data[i] = math.max(column.natural.data_width, column.word)
    words[i] = column.word
    narrowest[i] = math.min(column.word, MIN_WIDTH)
  end
  for _, step in ipairs({ { natural, natural }, { natural, data }, { natural, words }, { words, narrowest } }) do
    if sum(step[2]) <= room then
      return shrink(step[1], step[2], room)
    end
  end
  return cap(words, narrowest, width)
end

local function lay_out(columns, width)
  local room = width - 3 * #columns - 1
  local flows, narrowed = {}, {}
  for i, limit in ipairs(choose_widths(columns, room, width)) do
    local column = columns[i]
    flows[i] = limit < column.natural.width and flow(column.cells, limit) or column.natural
    room = room - flows[i].width
    if flows[i] ~= column.natural then
      narrowed[#narrowed + 1] = { index = i, missing = column.natural.width - flows[i].width }
    end
  end
  table.sort(narrowed, function(a, b)
    return a.missing < b.missing or a.missing == b.missing and a.index < b.index
  end)
  for _, item in ipairs(narrowed) do
    local current = flows[item.index]
    local wider = room > 0 and flow(columns[item.index].cells, current.width + room) or current
    if wider.height < current.height then
      flows[item.index] = wider
      room = room - wider.width + current.width
    end
  end
  return flows
end

local function border(flows, left, middle, right, row)
  local bars = vim.tbl_map(function(column)
    return ("─"):rep(column.width + 2)
  end, flows)
  return { spans = { rule(left .. table.concat(bars, middle) .. right) }, row = row }
end

local function text_line(flows, alignments, index, part, row)
  local spans = { rule("│") }
  for i, column in ipairs(flows) do
    local line = column.cells[index][part] or {}
    local space, before = column.width - wrap.width(line), 0
    if alignments[i] == "right" then
      before = space
    elseif alignments[i] == "center" then
      before = math.floor(space / 2)
    end
    spans[#spans + 1] = { text = (" "):rep(before + 1) }
    vim.list_extend(spans, line)
    spans[#spans + 1] = { text = (" "):rep(space - before + 1) }
    spans[#spans + 1] = rule("│")
  end
  return { spans = spans, row = row }
end

function M.render(source, width)
  local flows = lay_out(read_columns(source), width)
  local head, last = source.header.row, source.header.row + 1
  local heights, ruled = {}, false
  for index = 1, #source.rows + 1 do
    heights[index] = 1
    for _, column in ipairs(flows) do
      heights[index] = math.max(heights[index], #column.cells[index])
    end
    ruled = ruled or index > 1 and heights[index] > 1
  end
  local lines = { border(flows, "┌", "┬", "┐", head) }
  for part = 1, heights[1] do
    lines[#lines + 1] = text_line(flows, source.alignments, 1, part, head)
  end
  lines[#lines + 1] = border(flows, "├", "┼", "┤", last)
  for i, row in ipairs(source.rows) do
    if ruled and i > 1 then
      lines[#lines + 1] = border(flows, "├", "┼", "┤", last)
    end
    last = row.row
    for part = 1, heights[i + 1] do
      lines[#lines + 1] = text_line(flows, source.alignments, i + 1, part, last)
    end
  end
  lines[#lines + 1] = border(flows, "└", "┴", "┘", last)
  return lines
end

return M
