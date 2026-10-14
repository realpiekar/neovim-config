local api = vim.api
local M = {}
local max_syntax_bytes = 1000

local function scratch(source)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, source.lines)
  local highlighter = vim.treesitter.highlighter.active[source.like]
  if highlighter then
    vim.treesitter.start(buf, highlighter.tree:lang())
  else
    vim.bo[buf].syntax = vim.bo[source.like].syntax
  end
  return buf
end

local function syntax_layers(buf, lnum, line)
  if #line > max_syntax_bytes then
    return {}
  end
  local items, layers = require("diff.line_syntax").items(buf, lnum - 1, line), {}
  for _, item in ipairs(items.syntax) do
    layers[#layers + 1] = { from = item.col, to = item.end_col, group = item.hl_group, rank = 0 }
  end
  for _, item in ipairs(items.treesitter) do
    local own = item.metadata[item.id]
    layers[#layers + 1] = {
      from = item.col, to = item.end_col, group = item.hl_group,
      rank = tonumber(item.metadata.priority or own and own.priority) or vim.hl.priorities.treesitter,
    }
  end
  for index, layer in ipairs(layers) do
    layer.order = index
  end
  table.sort(layers, function(a, b)
    if a.rank == b.rank then
      return a.order < b.order
    end
    return a.rank < b.rank
  end)
  return layers
end

function M.expand_tabs(text, cells, tabstop)
  local parts, from = {}, 1
  local function push(part)
    part = vim.fn.strtrans(part)
    parts[#parts + 1], cells = part, cells + api.nvim_strwidth(part)
  end
  text = text:gsub("%z", "\n")
  for at in text:gmatch("()\t") do
    push(text:sub(from, at - 1))
    push((" "):rep(tabstop - cells % tabstop))
    from = at + 1
  end
  push(text:sub(from))
  return table.concat(parts), cells
end

local function groups_over(layers, from, to)
  local groups = {}
  for _, layer in ipairs(layers) do
    if layer.from <= from and layer.to >= to then
      groups[#groups + 1] = layer.group
    end
  end
  return groups
end

local function render(line, layers, tabstop)
  local cuts = { 0, #line }
  for _, layer in ipairs(layers) do
    cuts[#cuts + 1] = math.min(layer.from, #line)
    cuts[#cuts + 1] = math.min(layer.to, #line)
  end
  table.sort(cuts)
  local chunks, cells, text = {}, 0, nil
  for index = 1, #cuts - 1 do
    local from, to = cuts[index], cuts[index + 1]
    if from < to then
      text, cells = M.expand_tabs(line:sub(from + 1, to), cells, tabstop)
      chunks[#chunks + 1] = { text, groups_over(layers, from, to) }
    end
  end
  return chunks, cells
end

function M.capture(source, first, count, opts)
  local buf = type(source) == "number" and source or scratch(source)
  local highlighter = vim.treesitter.highlighter.active[buf]
  if highlighter then
    highlighter.tree:parse({ first - 1, first - 1 + count })
  end
  local words = {}
  for _, span in ipairs(opts.spans or {}) do
    words[span.lnum] = words[span.lnum] or {}
    table.insert(words[span.lnum], { from = span.from, to = span.to, group = "ReviewMinusEmph" })
  end
  local tabstop, rows = vim.bo[api.nvim_win_get_buf(opts.win)].tabstop, {}
  for offset, line in ipairs(api.nvim_buf_get_lines(buf, first - 1, first - 1 + count, false)) do
    local lnum = first + offset - 1
    local layers, moved, label = syntax_layers(buf, lnum, line), nil, nil
    if opts.label then
      moved, label = opts.label(lnum)
    end
    local group = moved and "ReviewMoved" or opts.line_group
    layers[#layers + 1] = { from = 0, to = #line, group = group }
    vim.list_extend(layers, not moved and words[lnum] or {})
    local chunks, cells = render(line, layers, tabstop)
    if moved and label ~= "" then
      chunks[#chunks + 1] = { " ", group }
      chunks[#chunks + 1] = { label, { group, "ReviewMovedLabel" } }
      cells = cells + 1 + api.nvim_strwidth(label)
    end
    rows[offset] = { lnum = lnum, chunks = chunks, cells = cells, group = group }
  end
  if buf ~= source then
    api.nvim_buf_delete(buf, { force = true })
  end
  return rows
end

local function skip_cells(text, skip)
  if skip == 0 or not text:find("[\128-\255]") then
    return text:sub(skip + 1)
  end
  local kept = {}
  for _, char in ipairs(vim.fn.split(text, "\\zs")) do
    if skip > 0 then
      skip = skip - api.nvim_strwidth(char)
      kept[1] = (" "):rep(-skip)
    else
      kept[#kept + 1] = char
    end
  end
  return table.concat(kept)
end

local function scrolled(chunks, leftcol)
  local shown, skip = {}, leftcol
  for _, chunk in ipairs(chunks) do
    local cells = api.nvim_strwidth(chunk[1])
    if skip < cells then
      shown[#shown + 1] = { skip_cells(chunk[1], skip), chunk[2] }
    end
    skip = math.max(skip - cells, 0)
  end
  return shown
end

function M.fit(rows, win, leftcol)
  local textoff = vim.fn.getwininfo(win)[1].textoff
  local numbered, lines = vim.wo[win].number or vim.wo[win].relativenumber, {}
  for index, row in ipairs(rows) do
    local number = numbered and tostring(row.lnum) or ""
    local prefix = #number < textoff and (" "):rep(textoff - #number - 1) .. number .. " " or number:sub(-textoff)
    local line = { { (" "):rep(leftcol) }, { prefix, { "LineNr", "ReviewMinus" } } }
    vim.list_extend(line, leftcol > 0 and scrolled(row.chunks, leftcol) or row.chunks)
    line[#line + 1] = { (" "):rep(math.max(vim.o.columns - math.max(row.cells - leftcol, 0), 1)), row.group }
    lines[index] = line
  end
  return lines
end

function M.build(source, first, count, opts)
  return M.fit(M.capture(source, first, count, opts), opts.win, 0)
end

function M.place(buf, ns, win, group, chunks, id)
  api.nvim__ns_set(ns, { wins = { win } })
  return api.nvim_buf_set_extmark(buf, ns, math.max(group[3] - 1, 0), 0, {
    id = id,
    virt_lines = chunks,
    virt_lines_above = group[4] > 0 or group[3] == 0,
    virt_lines_leftcol = true,
    virt_lines_overflow = "scroll",
  })
end

return M
