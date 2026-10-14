local api = vim.api
local M = {}

local everything = math.huge
local rounds = 8
local widest_prefix = 200
local plain = "x x"
local raw_tags = { "</script>", "</pre>", "</style>", "</textarea>" }
local html_names = {}
for name in ([[
  address article aside base basefont blockquote body caption center col colgroup dd details dialog dir div dl dt
  fieldset figcaption figure footer form frame frameset h1 h2 h3 h4 h5 h6 head header hr html iframe legend li link main
  menu menuitem nav noframes ol optgroup option p param search section summary table tbody td tfoot th thead title tr
  track ul
]]):gmatch("%S+") do
  html_names[name] = true
end
local single_line = { atx_heading = true, thematic_break = true }
local strict = { fenced_code_block = true, indented_code_block = true, html_block = true }
local walk

local function take_indent(line, pos, col, rest, limit)
  local taken = math.min(rest, limit)
  col, rest = col + taken, rest - taken
  while taken < limit do
    local byte = line:byte(pos)
    if byte == 32 then
      pos, col, taken = pos + 1, col + 1, taken + 1
    elseif byte == 9 then
      local width = 4 - col % 4
      local used = math.min(width, limit - taken)
      pos, col, rest, taken = pos + 1, col + used, width - used, taken + used
    else
      break
    end
  end
  return pos, col, rest, taken
end

local function enter(doc, row, chain)
  local line = doc.lines[row + 1]
  local pos, col, rest = 1, 0, 0
  for _, container in ipairs(chain) do
    if container.row == row then
      pos, col, rest = container.pos, container.col, container.rest
    elseif container.indent then
      local next_pos, next_col, next_rest, taken = take_indent(line, pos, col, rest, container.indent)
      if taken < container.indent and next_pos <= #line then
        return line, pos, col, rest, false
      end
      pos, col, rest = next_pos, next_col, next_rest
    else
      local next_pos, next_col, next_rest = take_indent(line, pos, col, rest, 3)
      if next_rest > 0 or line:byte(next_pos) ~= 62 then
        return line, pos, col, rest, false
      end
      pos, col, rest = take_indent(line, next_pos + 1, next_col + 1, 0, 1)
    end
  end
  return line, pos, col, rest, true
end

local function raw_line(doc, row, chain, indent)
  local line, pos, col, rest = enter(doc, row, chain)
  if indent then
    pos, _, rest = take_indent(line, pos, col, rest, indent)
  end
  return (" "):rep(rest) .. line:sub(pos)
end

local function text_line(doc, row, chain)
  local line, pos = enter(doc, row, chain)
  return line:match("^[ \t]*(.*)", pos)
end

local function is_blank(doc, row, chain)
  local line, pos = enter(doc, row, chain)
  return not line:find("[^ \t]", pos)
end

local function collect(doc, first, last, chain, read, indent)
  local lines = {}
  for row = first, last do
    lines[#lines + 1] = read(doc, row, chain, indent)
  end
  return lines
end

local function extend(chain, container)
  local longer = {}
  for index, value in ipairs(chain) do
    longer[index] = value
  end
  longer[#longer + 1] = container
  return longer
end

local function closes(line, pos, col, rest, marks)
  local start, _, _, indent = take_indent(line, pos, col, rest, everything)
  local closing = line:match("^([`~]+)[ \t]*$", start)
  return indent < 4 and closing ~= nil and vim.startswith(closing, marks)
end

local function normalize(label)
  label = label:find("[\128-\255]") and vim.fn.tolower(label) or label:lower()
  return vim.trim((label:gsub("%s+", " ")))
end

local function split_cells(line)
  line = vim.trim(line)
  local cells, cell, from = {}, "", 1
  for at in line:gmatch("()|") do
    if line:byte(at - 1) == 92 then
      cell, from = cell .. line:sub(from, at - 2), at
    else
      cells[#cells + 1] = vim.trim(cell .. line:sub(from, at - 1))
      cell, from = "", at + 1
    end
  end
  cells[#cells + 1] = vim.trim(cell .. line:sub(from))
  if #cells > 1 and cells[1] == "" then
    table.remove(cells, 1)
  end
  if #cells > 1 and cells[#cells] == "" then
    cells[#cells] = nil
  end
  return cells
end

local function hide(doc, row, chain)
  if doc.hidden[row] or doc.problem == "leak" then
    return
  end
  local line, pos = enter(doc, row, chain)
  local text = line:match("^[ \t]*(.*)", pos)
  doc.hidden[row] = line:sub(1, pos - 1) .. (text:find("^%[") and text or plain)
  doc.problem = "misread"
end

local function leak(doc, row)
  local region = doc.regions[row]
  if doc.problem ~= "misread" and not region.leaked then
    doc.problem, region.leaked = "leak", true
    doc.breaks[region.first] = row
  end
end

local function paragraph(row, lines)
  return { type = "paragraph", row = row, last_row = row + #lines - 1, text = table.concat(lines, "\n") }
end

local function read_paragraph(doc, first, last, chain)
  return paragraph(first, collect(doc, first, last, chain, text_line))
end

local function read_atx(doc, first, last, chain)
  local marks, text = text_line(doc, first, chain):match("^(#+)[ \t]*(.-)[ \t]*$")
  if not marks then
    return read_paragraph(doc, first, last, chain)
  end
  text = text:find("^#+$") and "" or text:gsub("[ \t]+#+$", "")
  return { type = "heading", row = first, last_row = last, level = #marks, text = text }
end

local function read_setext(doc, first, last, chain)
  local level = text_line(doc, last, chain):find("^=") and 1 or 2
  local text = table.concat(collect(doc, first, last - 1, chain, text_line), "\n")
  return { type = "heading", row = first, last_row = last, level = level, text = (text:gsub("%s+$", "")) }
end

local function check_fence(doc, first, last, chain, marks, closed, limit)
  for row = first + 1, last - 1 do
    local line, pos, col, rest = enter(doc, row, chain)
    if doc.regions[row] and closes(line, pos, col, rest, marks) then
      leak(doc, row)
    end
  end
  for row = last, closed and limit or first - 1 do
    local line, pos, col, rest, inside = enter(doc, row, chain)
    if not inside or closes(line, pos, col, rest, marks) then
      break
    elseif line:find(marks, 1, true) then
      hide(doc, row, chain)
    end
  end
end

local function read_fence(doc, first, last, chain, node, limit)
  local line, pos, col, rest = enter(doc, first, chain)
  local start, _, _, indent = take_indent(line, pos, col, rest, everything)
  local marks, info = line:match("^([`~]+)[ \t]*(.-)[ \t]*$", start)
  if not marks then
    return read_paragraph(doc, first, last, chain)
  end
  local delimiters = 0
  for child in node:iter_children() do
    delimiters = delimiters + (child:type() == "fenced_code_block_delimiter" and 1 or 0)
  end
  local closed = delimiters > 1
  check_fence(doc, first, last, chain, marks, closed, limit)
  return {
    type = "code",
    row = first,
    last_row = last,
    content_row = first + 1,
    info = info ~= "" and info or nil,
    language = info:match("^[^%s{,]+") or info:match("^{%s*%.?([%w_+-]+)"),
    lines = collect(doc, first + 1, closed and last - 1 or last, chain, raw_line, indent),
  }
end

local function read_indented(doc, first, last, chain)
  return {
    type = "code",
    row = first,
    last_row = last,
    content_row = first,
    lines = collect(doc, first, last, chain, raw_line, 4),
  }
end

local function read_html(doc, first, last, chain)
  return { type = "html", row = first, last_row = last, lines = collect(doc, first, last, chain, raw_line) }
end

local function read_rule(_, first, last)
  return { type = "rule", row = first, last_row = last }
end

local function read_table(doc, first, last, chain)
  local alignments = {}
  for index, cell in ipairs(split_cells(text_line(doc, first + 1, chain))) do
    local left, right = cell:find("^:"), cell:find(":$")
    alignments[index] = left and right and "center" or left and "left" or right and "right" or "none"
  end
  local rows = {}
  for row = first, last do
    if row ~= first + 1 then
      local cells = split_cells(text_line(doc, row, chain))
      for index = #cells + 1, #alignments do
        cells[index] = ""
      end
      for _ = #alignments + 1, #cells do
        local extra = table.remove(cells, #alignments + 1)
        if extra ~= "" then
          cells[#alignments] = cells[#alignments] == "" and extra or cells[#alignments] .. " | " .. extra
        end
      end
      rows[#rows + 1] = { row = row, cells = cells }
    end
  end
  local header = table.remove(rows, 1)
  return { type = "table", row = first, last_row = last, alignments = alignments, header = header, rows = rows }
end

local function read_definition(doc, first, last, chain)
  local lines = collect(doc, first, last, chain, text_line)
  local text, close = table.concat(lines, "\n"), 2
  while text:find("^[^%]]", close) do
    close = close + (text:byte(close) == 92 and 2 or 1)
  end
  local label = normalize(text:sub(2, close - 1))
  local url, title = text:match("^%]:%s*<([^\n<>]*)>(.*)$", close)
  if not url then
    url, title = text:match("^%]:%s*([^%s<]%S*)(.*)$", close)
  end
  local valid = url and (not title:find("%S") or title:find("^%s+([\"']).*%1%s*$") or title:find("^%s+%(.*%)%s*$"))
  if lines[1]:sub(1, 1) ~= "[" or label == "" or not valid then
    return paragraph(first, lines)
  end
  doc.refs.links[label] = doc.refs.links[label] or url:gsub("\\(%p)", "%1"):gsub("&amp;", "&")
end

local readers = {
  paragraph = read_paragraph,
  atx_heading = read_atx,
  setext_heading = read_setext,
  fenced_code_block = read_fence,
  indented_code_block = read_indented,
  html_block = read_html,
  thematic_break = read_rule,
  pipe_table = read_table,
  link_reference_definition = read_definition,
}

local function read_region(doc, first, chain, lazy)
  local region = doc.regions[first]
  if region.first ~= first then
    leak(doc, first)
    return read_paragraph(doc, first, first, chain)
  end
  local last, row = first, first + 1
  while doc.regions[row] == region do
    local line, pos, _, _, inside = enter(doc, row, chain)
    if line:find("[^ \t]", pos) then
      if not inside then
        leak(doc, row)
        break
      end
      last = row
    end
    row = row + 1
  end
  if region.kind == "callout" then
    return read_paragraph(doc, first, last, chain)
  elseif region.kind == "table" then
    if lazy or last == first then
      hide(doc, first, chain)
    end
    if lazy then
      hide(doc, first + 1, chain)
    end
    return read_table(doc, first, last, chain)
  end
  return { type = region.kind, row = first, last_row = last, lines = collect(doc, first, last, chain, raw_line) }
end

local function extent(doc, node, chain)
  local first, _, last, last_col = node:range()
  first, last = first - 1, last - 1
  if single_line[node:type()] then
    return first, first
  end
  if last_col > 0 then
    local line, pos = enter(doc, last, chain)
    last_col = line:sub(pos, last_col):find("[^ \t]") and last_col or 0
  end
  last = last_col == 0 and last - 1 or last
  while last > first and is_blank(doc, last, chain) do
    last = last - 1
  end
  return first, last
end

local function append(out, block)
  out[#out + 1] = block
end

local function fill(doc, out, last, chain)
  local row = out.next_row
  while row <= last do
    if not is_blank(doc, row, chain) then
      local first = row
      while row < last and not is_blank(doc, row + 1, chain) do
        row = row + 1
      end
      append(out, read_paragraph(doc, first, row, chain))
    end
    row = row + 1
  end
  out.next_row = math.max(out.next_row, last + 1)
end

local function split_callout(text)
  local name, title = text:match("^%[!(%a[%w_-]*)%]([^\n]*)$")
  if name and (title .. " "):find("^[-+]?%s") then
    return name:lower(), vim.trim(title:gsub("^[-+]", "", 1))
  end
end

local function read_quote(doc, first, last, chain, node)
  doc.text_row = nil
  local children = walk(doc, node, extend(chain, {}), first, last)
  local quote = { type = "quote", row = first, last_row = last, children = children }
  local block = children[1]
  if block and block.type == "paragraph" and block.row == first then
    local name, title = split_callout(block.text)
    if name then
      quote.callout, quote.title = name, title ~= "" and title or nil
      table.remove(children, 1)
    end
  end
  return quote
end

local function hide_code(doc, first, last, chain)
  for row = first, last do
    if is_blank(doc, row, chain) then
      break
    end
    hide(doc, row, chain)
  end
end

local function hide_items(doc, first, last, chain)
  for row = first, last do
    local text = text_line(doc, row, chain)
    local number, content = text:match("^(%d+)[.)][ \t]*(.*)$")
    content = content or text:match("^[-+*][ \t]*(.*)$")
    if not content or content ~= "" and (tonumber(number) or 1) == 1 then
      break
    end
    hide(doc, row, chain)
  end
end

local function hide_outside(doc, first, last, chain)
  for row = first + 1, last do
    local line, pos, _, _, inside = enter(doc, row, chain)
    if not inside and line:find("[^ \t]", pos) then
      return hide(doc, row, chain)
    end
  end
end

local function item_container(doc, row, chain)
  local line, pos, col, rest = enter(doc, row, chain)
  local start, start_col, _, before = take_indent(line, pos, col, rest, everything)
  local note = doc.footnotes[row] and line:match("^%[%^[^%]]+%]:", start)
  local marker = note or line:match("^[-+*]", start) or line:match("^%d+[.)]", start)
  if not marker then
    return
  end
  pos, col = start + #marker, start_col + #marker
  local next_pos, next_col, next_rest, after = take_indent(line, pos, col, 0, everything)
  if note then
    return { row = row, pos = next_pos, col = next_col, rest = next_rest, indent = 4 }, marker, true
  end
  if after > 4 or next_pos > #line then
    next_pos, next_col, next_rest = take_indent(line, pos, col, 0, 1)
    after = 1
  end
  return { row = row, pos = next_pos, col = next_col, rest = next_rest, indent = before + #marker + after }, marker
end

local function read_footnote(doc, marker, children, first, last)
  local block = children[1]
  if block and block.text == "" then
    table.remove(children, 1)
  elseif block and block.text and block.text:find("^\n") then
    block.row, block.text = block.row + 1, block.text:sub(2)
  end
  local label = marker:match("^%[%^(.+)%]:$")
  doc.refs.footnotes[normalize(label)] = true
  return { type = "footnote", row = first, last_row = last, label = label, children = children }
end

local function read_task(item)
  local block = item.children[1]
  if block and block.type == "paragraph" and block.row == item.row then
    local mark, text = block.text:match("^%[([ xX])%][ \t]+([^ \t\n].*)$")
    if mark then
      item.task, block.text = mark == " " and "unchecked" or "checked", text
    end
  end
end

local function read_list(doc, node, chain, out)
  local list
  for child in node:iter_children() do
    if child:type() == "list_item" then
      local first, last = extent(doc, child, chain)
      fill(doc, out, first - 1, chain)
      local container, marker, note = item_container(doc, first, chain)
      if not container then
        fill(doc, out, last, chain)
        list = nil
      else
        doc.text_row = nil
        local children, loose = walk(doc, child, extend(chain, container), first, last)
        if note then
          append(out, read_footnote(doc, marker, children, first, last))
          list = nil
        else
          local number = tonumber(marker:match("%d+"))
          if not list then
            list = {
              type = "list", row = first, last_row = last, ordered = number ~= nil, start = number or 1, tight = true, items = {},
            }
            append(out, list)
          end
          if loose or first > list.last_row + 1 then
            list.tight = false
          end
          local item = { row = first, last_row = last, number = number and list.start + #list.items, children = children }
          read_task(item)
          table.insert(list.items, item)
          list.last_row = last
        end
        out.next_row = last + 1
      end
    end
  end
end

local function read_children(doc, node, chain, out, limit)
  for child in node:iter_children() do
    local kind = child:type()
    local reader = readers[kind] or kind == "block_quote" and read_quote
    if kind == "section" or kind == "ERROR" then
      read_children(doc, child, chain, out, limit)
    elseif reader or kind == "list" then
      local first, last = extent(doc, child, chain)
      if first >= out.next_row then
        fill(doc, out, first - 1, chain)
        if strict[kind] and #chain > 0 then
          hide_outside(doc, first, last, chain)
        end
        if kind == "indented_code_block" and first == doc.text_row then
          hide_code(doc, first, last, chain)
        elseif kind == "list" and first == out.text_row then
          hide_items(doc, first, last, chain)
        end
        out.loose = out.loose or out.last_row and first > out.last_row + 1
        if kind == "list" then
          read_list(doc, child, chain, out)
        elseif doc.regions[first] and kind == "atx_heading" then
          append(out, read_region(doc, first, chain, first == doc.text_row and first ~= out.text_row))
          last = out[#out].last_row
        else
          append(out, reader(doc, first, last, chain, child, limit))
        end
        out.next_row = math.max(out.next_row, last + 1)
        out.last_row = last
        if kind == "paragraph" or kind == "link_reference_definition" then
          out.text_row, doc.text_row = last + 1, last + 1
        end
      end
    end
  end
end

function walk(doc, node, chain, first, last)
  local out = { next_row = first }
  read_children(doc, node, chain, out, last)
  fill(doc, out, last, chain)
  local loose = out.loose
  out.next_row, out.last_row, out.text_row, out.loose = nil, nil, nil, nil
  return out, loose
end

local function split_prefix(line)
  local pos, col, rest = 1, 0, 0
  local quotes, quote_col, item = 0, 0, false
  while true do
    local start, start_col = take_indent(line, pos, col, rest, everything)
    local marker = line:match("^>", start) or line:match("^[-+*]%f[ \t]", start) or line:match("^%d+[.)]%f[ \t]", start)
    if not marker then
      return line:sub(1, start - 1), line:sub(start), { quotes = quotes, indent = start_col - quote_col, item = item }
    elseif marker == ">" then
      pos, col, rest = take_indent(line, start + 1, start_col + 1, 0, 1)
      quotes, quote_col, item = quotes + 1, col, false
    else
      pos, col, rest, item = start + #marker, start_col + #marker, 0, true
    end
  end
end

local function follow(place, line)
  local pos, col, rest = 1, 0, 0
  for _ = 1, place.quotes do
    local start, start_col = take_indent(line, pos, col, rest, everything)
    if line:byte(start) ~= 62 then
      return
    end
    pos, col, rest = take_indent(line, start + 1, start_col + 1, 0, 1)
  end
  local start, _, _, indent = take_indent(line, pos, col, rest, everything)
  if start > #line then
    return "", line, 0
  elseif not place.item or indent >= place.indent then
    local lead = rest > 0 and line:sub(1, pos - 2) .. " " or line:sub(1, pos - 1)
    return line:sub(start), lead .. (" "):rep(math.min(indent, place.indent)), indent - place.indent
  end
end

local function is_tag(text)
  if text:find("^</%a[%w-]*%s*>[ \t]*$") then
    return true
  end
  local rest = text:match("^<%a[%w-]*(.*)$")
  while rest do
    local name_end = rest:match("^%s+[%a_:][%w_.:-]*()")
    if not name_end then
      return rest:find("^%s*/?>[ \t]*$") ~= nil
    end
    rest = rest:sub(name_end)
    rest = rest:match("^%s*=%s*\"[^\"]*\"(.*)$") or rest:match("^%s*=%s*'[^']*'(.*)$")
      or rest:match("^%s*=%s*[^%s\"'=<>`]+(.*)$") or rest
  end
  return false
end

local function html_ending(text, starts_block)
  local name = text:lower():match("^</?(%a[%w-]*)%f[%s/>%z]")
  if text:find("^<!%-%-") then
    return { "-->" }
  elseif text:find("^<%?") then
    return { "?>" }
  elseif text:find("^<!%[CDATA%[") then
    return { "]]>" }
  elseif text:find("^<!%a") then
    return { ">" }
  elseif name and text:find("^<%a") and vim.list_contains(raw_tags, "</" .. name .. ">") then
    return raw_tags
  elseif name and html_names[name] or starts_block and is_tag(text) then
    return {}
  end
end

local function contains_any(line, endings)
  line = line:lower()
  return vim.iter(endings):any(function(ending)
    return line:find(ending:lower(), 1, true) ~= nil
  end)
end

local function math_end(doc, row, text, place)
  if #vim.trim(text) >= 4 and text:find("%$%$%s*$") then
    return row
  end
  for below_row = row + 1, row < doc.math_stop and 0 or #doc.lines - 1 do
    local below = follow(place, doc.lines[below_row + 1])
    if not below or below == "" or below:find("^```") or below:find("^~~~") then
      doc.math_stop = below_row
      return
    elseif below:find("%$%$%s*$") then
      return below_row
    end
  end
  doc.math_stop = math.max(doc.math_stop, #doc.lines)
end

local function starts_block(text)
  return text:find("^>") or text:find("^[-+*]%f[ \t%z]") or text:find("^%d+[.)]%f[ \t%z]") or text:find("^#+%f[ \t%z]")
    or text:find("^```") or text:find("^~~~") or text:find("^([-*_])[ \t]*%1[ \t]*%1[-*_ \t]*$") or html_ending(text) ~= nil
end

local function heads_table(doc, row, text, place)
  local delimiter, _, deeper = follow(place, doc.lines[row + 2] or "")
  if not delimiter or delimiter == "" or deeper > 3 or starts_block(text)
    or delimiter:find("^%-[ \t]") or delimiter:find("[^-:| \t]") then
    return false
  end
  local cells = split_cells(delimiter)
  for _, cell in ipairs(cells) do
    if not cell:find("^:?%-+:?$") then
      return false
    end
  end
  local clear = delimiter:find("|", 1, true) or text:find("^|") and (delimiter:find("^:?%-%-") or delimiter:find("^%-:"))
  return clear and #cells == #split_cells(text)
end

local function ends_block(doc, row, place)
  local above = doc.lines[row]
  if place.item or not above or doc.regions[row - 1] or doc.fence_end == row - 1 then
    return true
  end
  local _, text, outer = split_prefix(above)
  return text == "" or outer.quotes < place.quotes or text:find("^#+%f[ \t%z]")
    or text:find("^%-+[ \t]*$") or text:find("^=+[ \t]*$")
end

local function opens_quote(doc, row, place)
  local above = doc.lines[row]
  return place.quotes > (above and not place.item and select(3, split_prefix(above)).quotes or 0)
end

local function open_region(doc, row, text, place)
  if split_callout(text) and opens_quote(doc, row, place) then
    return { kind = "callout", last = row }
  elseif text:find("^%$%$") then
    local last = math_end(doc, row, text, place)
    return last and { kind = "math", last = last }
  elseif text:find("^<") then
    local endings = html_ending(text, ends_block(doc, row, place))
    return endings and { kind = "html", endings = endings }
  elseif text:find("|", 1, true) and heads_table(doc, row, text, place) then
    return { kind = "table" }
  end
end

local function region_done(region, row, text)
  return region.last == row or region.endings and region.endings[1] and contains_any(text, region.endings)
end

local function region_line(region, row, line)
  local text, lead, deeper = follow(region.place, line)
  if not text or text == "" and not (region.endings and region.endings[1]) then
    return
  elseif region.kind == "table" and row > region.first + 1 and (deeper > 3 or starts_block(text)) then
    return
  end
  return text, text == "" and lead or lead .. "# x"
end

local function shapes_blocks(text)
  return text == "" or text:find("^[-_*][-_* \t]*$") or text:find("^=+[ \t]*$") or text:find("^#+[ \t]*$") or text:find("^%+$")
    or text:find("^%d+[.)]$") or text:find("^```") or text:find("^~~~") or text:find("^<") and html_ending(text, true)
end

local function mask_block(doc, row, line, state)
  if not line:find("[^ \t]") then
    state.definition = false
    return line
  end
  local words = not state.definition and not line:find("|", 1, true)
    and line:match("^[%s>%-*+%d.)_]*()[%a\128-\255\"'(!?,;:/\\@%%&{]")
  if words then
    return line:sub(1, words - 1) .. plain
  end
  local prefix, text, place = split_prefix(line)
  local note = text:match("^%[%^[^%]]+%]:[ \t]*")
  if note then
    doc.footnotes[row] = true
    local content = text:sub(#note + 1)
    prefix, text, place = split_prefix(prefix .. "-   " .. (content == "" and plain or content))
  end
  local marks = text:match("^(```+)[^`]*$") or text:match("^~~~+")
  if marks then
    place.marks, place.top = marks, prefix == ""
    state.fence = place
    return prefix .. text
  end
  local region = open_region(doc, row, text, place)
  if region then
    region.first, region.place = row, place
    doc.regions[row] = region
    state.region = not region_done(region, row, text) and region or nil
    return prefix .. "# x"
  elseif text:find("^##?#?#?#?#?[ \t]") then
    return prefix .. "# x"
  elseif text:find("^%[") and not text:find("^%[[^%[%]\\]*%][^:]") then
    state.definition = true
  end
  return prefix .. ((state.definition or shapes_blocks(text)) and text or plain)
end

local function mask(doc, row, line, state)
  if state.region then
    local text, masked = region_line(state.region, row, line)
    if text and doc.breaks[state.region.first] ~= row then
      doc.regions[row] = state.region
      if region_done(state.region, row, text) then
        state.region = nil
      end
      return masked
    end
    state.region = nil
  end
  if state.fence and follow(state.fence, line) then
    local marks, top = state.fence.marks, state.fence.top
    if not line:find(marks, 1, true) then
      return line
    end
    local closing = line:match("^[%s>]*([`~]+)[ \t]*$")
    if closing and vim.startswith(closing, marks) and (not top or closes(line, 1, 0, 0, marks)) then
      state.fence, doc.fence_end = nil, row
      return line
    end
    return top and "x" or line
  end
  state.fence = nil
  return mask_block(doc, row, line, state)
end

local function limit_depth(line)
  if #line <= widest_prefix then
    return line
  end
  local prefix = line:match("^[%s>%-*+%d.)]*")
  if #prefix <= widest_prefix or not prefix:find("[%s>]") then
    return line
  end
  return prefix:match("^%s*"):sub(1, widest_prefix / 2) .. plain
end

local function grammar_text(doc, from)
  doc.regions, doc.footnotes, doc.math_stop = {}, {}, 0
  local lines, state, last = { "" }, {}, 1
  for index, line in ipairs(doc.lines) do
    if index <= from then
      line = ""
    else
      line = doc.hidden[index - 1] or mask(doc, index - 1, line, state)
    end
    lines[index + 1] = limit_depth(line)
    last = line:find("%S") and index + 1 or last
  end
  return table.concat(lines, "\n", 1, last) .. "\n"
end

local function read_lines(buf)
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  for index, line in ipairs(lines) do
    if line:find("[%z\r]") then
      lines[index] = line:gsub("\r$", ""):gsub("%z", "\239\191\189")
    end
  end
  return lines
end

local function read_frontmatter(lines)
  local fence = lines[1]:match("^(%-%-%-)%s*$") or lines[1]:match("^(%+%+%+)%s*$")
  if not fence or not (lines[2] or ""):find("%S") then
    return
  end
  for index = 2, #lines do
    if lines[index]:match("^(%S+)%s*$") == fence then
      return {
        type = "frontmatter",
        row = 0,
        last_row = index - 1,
        language = fence == "---" and "yaml" or "toml",
        lines = vim.list_slice(lines, 2, index - 1),
      }
    end
  end
end

function M.parse(buf)
  local doc = { lines = read_lines(buf), hidden = {}, breaks = {} }
  local frontmatter = read_frontmatter(doc.lines)
  local first = frontmatter and frontmatter.last_row + 1 or 0
  local blocks
  for _ = 1, rounds do
    doc.refs, doc.text_row, doc.problem = { links = {}, footnotes = {} }, nil, nil
    local root = vim.treesitter.get_string_parser(grammar_text(doc, first), "markdown"):parse()[1]:root()
    blocks = walk(doc, root, {}, first, #doc.lines - 1)
    if not doc.problem then
      break
    end
  end
  if frontmatter then
    table.insert(blocks, 1, frontmatter)
  end
  return blocks, doc.refs
end

return M
