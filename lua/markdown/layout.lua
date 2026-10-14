local blocks = require("markdown.blocks")
local code = require("markdown.code")
local grid = require("markdown.table")
local inline = require("markdown.inline")
local wrapping = require("markdown.wrap")
local M = {}

local bullets = { "•", "◦", "▪" }
local heading_rules = { "━", "─" }
local spaced = { code = true, table = true, quote = true, math = true, html = true, heading = true, rule = true }
local superscripts = { "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹", ["0"] = "⁰" }

local callouts = {
  note = { icon = "󰋽", group = "MarkdownNote" },
  tip = { icon = "󰌶", group = "MarkdownTip" },
  important = { icon = "󰅾", group = "MarkdownImportant" },
  warning = { icon = "󰀪", group = "MarkdownWarning" },
  caution = { icon = "󰳦", group = "MarkdownCaution" },
}
for name, base in pairs({
  info = "note", todo = "note", abstract = "note", summary = "note", tldr = "note",
  hint = "tip", success = "tip", check = "tip", done = "tip",
  example = "important",
  question = "warning", help = "warning", faq = "warning", attention = "warning",
  failure = "caution", fail = "caution", missing = "caution", danger = "caution", error = "caution", bug = "caution",
}) do
  callouts[name] = callouts[base]
end

local render_blocks

local function bytes(spans)
  local total = 0
  for _, span in ipairs(spans) do
    total = total + #span.text
  end
  return total
end

local function plain(spans)
  local parts = {}
  for index, span in ipairs(spans) do
    parts[index] = span.text
  end
  return table.concat(parts)
end

local function styled(span, group)
  local hl = { group }
  for index, name in ipairs(span.hl or {}) do
    hl[index + 1] = name
  end
  return { text = span.text, hl = hl, url = span.url, line = span.line }
end

local function prefixed(lines, first, rest)
  local blank_rest = plain(rest):find("^%s*$") ~= nil
  local out = {}
  for index, line in ipairs(lines) do
    local prefix = index == 1 and first or rest
    if index > 1 and blank_rest and #line.spans == 0 and not line.bg then
      prefix = {}
    end
    local spans = {}
    for position, span in ipairs(prefix) do
      spans[position] = span
    end
    for _, span in ipairs(line.spans) do
      spans[#spans + 1] = span
    end
    out[index] = {
      spans = spans, row = line.row, bg = line.bg, anchor = line.anchor,
      bg_col = line.bg and (line.bg_col or 0) + bytes(prefix) or nil,
    }
  end
  return out
end

local function wrapped(spans, width, row)
  while #spans > 1 and spans[#spans].text == "\n" do
    spans[#spans] = nil
  end
  local lines, last = {}, row
  for index, fragment in ipairs(wrapping.wrap(spans, width)) do
    local source = fragment[1] and fragment[1].line
    last = math.max(last, source and row + source or last)
    lines[index] = { spans = fragment, row = last }
  end
  return lines
end

local function rule(char, width, row)
  return { spans = { { text = char:rep(width), hl = { "MarkdownRule" } } }, row = row }
end

local function slug(state, text)
  local name = vim.fn.tolower(vim.trim(text)):gsub("[%z\1-\31!-,./:-@%[-^`{-~]", ""):gsub("\226\128[\144-\191]", "")
  name = name:gsub(" ", "-")
  local seen = state.slugs[name]
  state.slugs[name] = (seen or 0) + 1
  return seen and name .. "-" .. seen or name
end

local function cells_of(spans)
  local cells = {}
  for _, span in ipairs(spans) do
    for _, char in ipairs(vim.fn.split(span.text, "\\zs")) do
      cells[#cells + 1] = { char = char, hl = span.hl, size = vim.api.nvim_strwidth(char) }
    end
  end
  return cells
end

local function join(cells, first, last)
  local spans, start = {}, first
  for index = first, last do
    if index == last or cells[index + 1].hl ~= cells[start].hl then
      local chars = {}
      for position = start, index do
        chars[#chars + 1] = cells[position].char
      end
      spans[#spans + 1] = { text = table.concat(chars), hl = cells[start].hl }
      start = index + 1
    end
  end
  return spans
end

local function chop(spans, width)
  if wrapping.width(spans) <= width then
    return { spans }
  end
  local cells, lines = cells_of(spans), {}
  local first, used, index = 1, 0, 1
  while index <= #cells do
    if used + cells[index].size > width and index > first then
      local last = index - 1
      for position = last, math.max(first, last - math.floor(width / 3)), -1 do
        if cells[position].char == " " then
          last = position
          break
        end
      end
      lines[#lines + 1] = join(cells, first, last)
      first, used, index = last + 1, 0, last + 1
    end
    used, index = used + cells[index].size, index + 1
  end
  lines[#lines + 1] = join(cells, first, #cells)
  return lines
end

local function source_lines(lines, language, width, row)
  local out = {}
  for index, spans in ipairs(code.render(lines, language)) do
    for part, fragment in ipairs(chop(spans, math.max(width, 8))) do
      out[#out + 1] = { spans = fragment, row = row + index - 1, continued = part > 1 }
    end
  end
  return out
end

local function code_box(lines, language, width, row, last_row, content_row)
  local out = { { spans = {}, row = row, bg = "MarkdownCodeBlock" } }
  for _, line in ipairs(source_lines(lines, language, width - 4, content_row)) do
    local margin = line.continued and { text = "↪ ", hl = { "MarkdownRule" } } or { text = "  " }
    local spans = #line.spans == 0 and {} or { margin }
    for _, span in ipairs(line.spans) do
      spans[#spans + 1] = span
    end
    out[#out + 1] = { spans = spans, row = line.row, bg = "MarkdownCodeBlock" }
  end
  out[#out + 1] = { spans = {}, row = last_row, bg = "MarkdownCodeBlock" }
  return out
end

local renderers = {}

function renderers.heading(state, block, width)
  local spans = {}
  for index, span in ipairs(inline.parse(block.text, state.refs)) do
    spans[index] = styled(span, "MarkdownHeading")
  end
  local lines = wrapped(spans, width, block.row)
  lines[1].anchor = slug(state, plain(spans))
  if heading_rules[block.level] then
    lines[#lines + 1] = rule(heading_rules[block.level], width, block.last_row)
  end
  return lines
end

function renderers.paragraph(state, block, width)
  return wrapped(inline.parse(block.text, state.refs), width, block.row)
end

function renderers.rule(_, block, width)
  return { rule("─", width, block.row) }
end

function renderers.code(_, block, width)
  return code_box(block.lines, block.language, width, block.row, block.last_row, block.content_row)
end

function renderers.math(_, block, width)
  local lines = {}
  for index, text in ipairs(block.lines) do
    for _, spans in ipairs(chop({ { text = text, hl = { "MarkdownMath" } } }, width - 2)) do
      lines[#lines + 1] = { spans = spans, row = block.row + index - 1 }
    end
  end
  return prefixed(lines, { { text = "  " } }, { { text = "  " } })
end

function renderers.frontmatter(_, block, width)
  local lines = source_lines(block.lines, block.language, width, block.row + 1)
  table.insert(lines, 1, rule("─", width, block.row))
  lines[#lines + 1] = rule("─", width, block.last_row)
  return lines
end

function renderers.table(state, block, width)
  local function parse(row)
    return {
      row = row.row,
      cells = vim.tbl_map(function(cell)
        return inline.parse(cell, state.refs)
      end, row.cells),
    }
  end
  return grid.render({
    alignments = block.alignments, header = parse(block.header), rows = vim.tbl_map(parse, block.rows),
    row = block.row, last_row = block.last_row,
  }, width)
end

function renderers.html(state, block, width)
  local text = table.concat(block.lines, "\n")
  local tag = text:match("^%s*<(%a+)")
  if tag and vim.tbl_contains({ "pre", "script", "style", "textarea" }, tag:lower()) then
    return code_box(block.lines, "html", width, block.row, block.last_row, block.row)
  end
  text = text:gsub("<[lL][iI]>", "• "):gsub("(</[tT][dDhH]>)%s*(<[tT][dDhH])", "%1 │ %2")
  return vim.tbl_filter(function(line)
    return plain(line.spans):find("%S") ~= nil
  end, wrapped(inline.parse(text, state.refs), width, block.row))
end

function renderers.list(state, block, width, depth)
  local digits = 0
  for index, item in ipairs(block.items) do
    digits = math.max(digits, #tostring(item.number or block.start or index))
  end
  local lines = {}
  for index, item in ipairs(block.items) do
    local number = tostring(item.number or index)
    local marker = {
      { text = block.ordered and (" "):rep(digits - #number) .. number .. ". " or bullets[depth % #bullets + 1] .. " " },
    }
    if item.task then
      local checked = item.task == "checked"
      marker[block.ordered and 2 or 1] = {
        text = checked and "󰱒 " or "󰄱 ", hl = { checked and "MarkdownChecked" or "MarkdownUnchecked" },
      }
    end
    local indent = wrapping.width(marker)
    local children = render_blocks(state, item.children, math.max(width - indent, 8), depth + 1, block.tight)
    if #children == 0 then
      children = { { spans = {}, row = item.row } }
    end
    if index > 1 and not block.tight then
      lines[#lines + 1] = { spans = {}, row = lines[#lines].row }
    end
    vim.list_extend(lines, prefixed(children, marker, { { text = (" "):rep(indent) } }))
  end
  return lines
end

function renderers.quote(state, block, width, depth)
  local callout = block.callout and (callouts[block.callout] or callouts.note)
  local lines = render_blocks(state, block.children, math.max(width - 2, 8), depth)
  if callout then
    local title = block.title or block.callout:sub(1, 1):upper() .. block.callout:sub(2)
    local spans = { { text = callout.icon .. " ", hl = { callout.group } } }
    for _, span in ipairs(inline.parse(title, state.refs)) do
      spans[#spans + 1] = styled(span, callout.group)
    end
    lines = vim.list_extend(wrapped(spans, math.max(width - 2, 8), block.row), lines)
  elseif #lines == 0 then
    lines = { { spans = {}, row = block.row } }
  end
  for index, line in ipairs(lines) do
    local spans, col = {}, 0
    for position, span in ipairs(line.spans) do
      spans[position] = (not line.bg or col < (line.bg_col or 0)) and styled(span, "MarkdownQuote") or span
      col = col + #span.text
    end
    lines[index] = {
      spans = spans, row = line.row, anchor = line.anchor,
      bg = line.bg or "MarkdownQuoteBackground", bg_col = line.bg and line.bg_col or 0,
    }
  end
  local bar = { { text = "▎ ", hl = { "MarkdownQuoteBar", callout and callout.group } } }
  lines = prefixed(lines, bar, bar)
  for _, line in ipairs(lines) do
    if line.bg == "MarkdownQuoteBackground" then
      line.bg_col = 0
    end
  end
  return lines
end

function renderers.footnote(state, block, width, depth)
  local label = block.label:find("^%d+$") and block.label:gsub("%d", function(digit)
    return superscripts[tonumber(digit)] or superscripts[digit]
  end) or "[" .. block.label .. "]"
  local marker = { { text = label .. " ", hl = { "MarkdownFootnote" } } }
  local indent = wrapping.width(marker)
  local lines = render_blocks(state, block.children, math.max(width - indent, 8), depth)
  if #lines == 0 then
    lines = { { spans = {}, row = block.row } }
  end
  lines = prefixed(lines, marker, { { text = (" "):rep(indent) } })
  lines[1].anchor = "fn-" .. block.label
  return lines
end

local function literal(state, block)
  local lines = {}
  for index, text in ipairs(vim.api.nvim_buf_get_lines(state.buf, block.row, block.last_row + 1, false)) do
    lines[index] = { spans = { { text = text } }, row = block.row + index - 1 }
  end
  return lines
end

local function render_block(state, block, width, depth)
  local ok, result = pcall(renderers[block.type], state, block, width, depth)
  if ok then
    return result
  end
  state.errors[#state.errors + 1] = ("%s at line %d: %s"):format(block.type, block.row + 1, result)
  return literal(state, block)
end

function render_blocks(state, children, width, depth, tight)
  local lines, previous = {}, nil
  for _, block in ipairs(children) do
    local rendered = render_block(state, block, width, depth)
    if #rendered > 0 then
      local joined = tight and not spaced[block.type] and not spaced[previous]
        or previous == "footnote" and block.type == "footnote"
      if previous and not joined then
        lines[#lines + 1] = { spans = {}, row = lines[#lines].row }
      end
      vim.list_extend(lines, rendered)
      previous = block.type
    end
  end
  return lines
end

function M.render(buf, width)
  local parsed, refs = blocks.parse(buf)
  local state = { buf = buf, refs = refs, slugs = {}, errors = {} }
  local lines = render_blocks(state, parsed, math.max(width, 8), 0)
  if #lines == 0 then
    lines = { { spans = {}, row = 0 } }
  end
  local row = 0
  for _, line in ipairs(lines) do
    row = math.max(row, line.row)
    line.row = row
  end
  return lines, state.errors
end

return M
