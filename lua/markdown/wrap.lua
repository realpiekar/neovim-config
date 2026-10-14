local api, fn = vim.api, vim.fn
local byte = string.byte
local M = {}

local SPACE, NEWLINE = 32, 10
local CONTROL = "[%z\1-\8\11-\31\127]"
local SEPARATORS = { ["/"] = true, ["-"] = true, ["_"] = true, ["?"] = true, ["&"] = true, ["="] = true, ["."] = true }
local combining = {}

local function measure(text)
  if not text:find("[^ -~]") then
    return #text
  end
  if text:find("%c") then
    text = text:gsub(CONTROL, "^?")
  end
  return api.nvim_strwidth(text)
end

local function is_combining(char)
  if combining[char] == nil then
    combining[char] = #fn.split(" " .. char, "\\zs") == 1
  end
  return combining[char]
end

local function same_style(a, b)
  if a.url ~= b.url or a.line ~= b.line then
    return false
  end
  local left, right = a.hl, b.hl
  if left == right then
    return true
  end
  local count = left and #left or 0
  if count ~= (right and #right or 0) then
    return false
  end
  for i = 1, count do
    if left[i] ~= right[i] then
      return false
    end
  end
  return true
end

local function flatten(spans)
  local texts, runs, size, last = {}, {}, 0, nil
  for _, span in ipairs(spans) do
    if span.text ~= "" then
      texts[#texts + 1] = span.text
      size = size + #span.text
      if last and same_style(last.span, span) then
        last.stop = size
      else
        last = { span = span, stop = size }
        runs[#runs + 1] = last
      end
    end
  end
  local text = table.concat(texts)
  if text:find("\t", 1, true) then
    text = text:gsub("\t", " ")
  end
  return text, runs
end

local function is_space(text, at)
  if byte(text, at) ~= SPACE then
    return false
  end
  local code = byte(text, at + 1)
  return not code or code < 204 or not is_combining(text:match("^.[\128-\191]*", at + 1))
end

local function word_end(text, at)
  local plain, code = true, byte(text, at)
  while code and code ~= NEWLINE and not is_space(text, at) do
    if code < 32 or code > 126 then
      plain = false
    end
    at = at + 1
    code = byte(text, at)
  end
  return at - 1, plain
end

local function pieces(chars, cells)
  local list, from = {}, 1
  while from <= #chars do
    local to, total = from, 0
    while chars[to] and not SEPARATORS[chars[to]] do
      to = to + 1
    end
    while SEPARATORS[chars[to]] do
      to = to + 1
    end
    for i = from, to - 1 do
      total = total + cells[i]
    end
    list[#list + 1] = { from = from, to = to - 1, cells = total }
    from = to
  end
  return list
end

local function close(rows, first, last)
  if last >= first then
    rows[#rows + 1] = { first, last }
  end
end

local function split_word(rows, text, from, to, first, last, used, width)
  local chars = fn.split(text:sub(from, to):gsub("%z", "\1"), "\\zs")
  local cells = vim.tbl_map(measure, chars)
  for _, piece in ipairs(pieces(chars, cells)) do
    if used + piece.cells > width and used > 0 then
      close(rows, first, last)
      first, last, used = from, from - 1, 0
    end
    for i = piece.from, piece.to do
      if used + cells[i] > width and used > 0 then
        close(rows, first, last)
        first, used = from, 0
      end
      last, used = from + #chars[i] - 1, used + cells[i]
      from = last + 1
    end
  end
  return first, last, used
end

local function layout(text, width)
  local rows = {}
  local first, last, used, at = 1, 0, 0, 1
  while true do
    local from = at
    while is_space(text, from) do
      from = from + 1
    end
    local gap = from - at
    if #rows > 0 and last < first then
      first, last, gap = from, from - 1, 0
    end
    local to, plain = word_end(text, from)
    local cells = plain and to - from + 1 or measure(text:sub(from, to))
    if cells > 0 then
      if used + gap + cells <= width then
        last, used = to, used + gap + cells
      elseif cells <= width then
        close(rows, first, last)
        first, last, used = from, to, cells
      else
        first, last, used = split_word(rows, text, from, to, first, last, used + gap, width)
      end
    elseif from > #text and used + gap <= width then
      last = from - 1
    end
    at = to + 1
    if at > #text then
      rows[#rows + 1] = { first, last }
      return rows
    end
    if byte(text, at) == NEWLINE then
      rows[#rows + 1] = { first, last }
      at = at + 1
      first, last, used = at, at - 1, 0
    end
  end
end

function M.width(spans)
  local texts = {}
  for _, span in ipairs(spans) do
    if span.text ~= "\n" then
      texts[#texts + 1] = span.text
    end
  end
  return measure(#texts == 1 and texts[1] or table.concat(texts))
end

function M.longest_word(spans)
  local text = flatten(spans)
  local longest, at = 0, 1
  while at <= #text do
    local to, plain = word_end(text, at)
    longest = math.max(longest, plain and to - at + 1 or measure(text:sub(at, to)))
    at = to + 2
  end
  return longest
end

function M.wrap(spans, width)
  local text, runs = flatten(spans)
  local lines, index = {}, 1
  for i, row in ipairs(layout(text, math.max(1, width))) do
    local line, at, last = {}, row[1], row[2]
    while at <= last do
      while runs[index].stop < at do
        index = index + 1
      end
      local span, stop = runs[index].span, math.min(runs[index].stop, last)
      line[#line + 1] = { text = text:sub(at, stop), hl = span.hl, url = span.url, line = span.line }
      at = stop + 1
    end
    lines[i] = line
  end
  return lines
end

return M
