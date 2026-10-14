local M = {}

local weights = { common = 0.3, rare = 1.8, length = 0.6, mark = 0.12 }
local full_length = 12

local operators = {}
for operator in ([[=> -> <- :: := == != <= >= && || ?. ?? += -= *= /= .. ... ..= |> ++ :+ +: === !== =!= <> <: >: ~> >>= !! ** ${]]):gmatch("%S+") do
  operators[operator] = true
end

local function match_end(line, pattern, from)
  local _, last = line:find(pattern, from)
  return last
end

local function number_end(line, from)
  return match_end(line, "^%d+([-/.])%d+%1%d+", from) or match_end(line, "^%d[%d_]*%.%d[%w_]*", from)
end

local function read_token(line, from)
  local word_end = match_end(line, "^[%w_\128-\255]+", from)
  if word_end then
    return line:find("^%d", from) and number_end(line, from) or word_end, true
  elseif operators[line:sub(from, from + 2)] then
    return from + 2, false
  elseif operators[line:sub(from, from + 1)] then
    return from + 1, false
  end
  local name_end = match_end(line, "^[$@#][%w_]+", from)
  return name_end or from, name_end ~= nil
end

local function read_line(line, row, tokens)
  local count = #tokens
  local first = count + 1
  local previous_end = 0
  local from = line:find("%S")
  while from do
    local to, word = read_token(line, from)
    count = count + 1
    tokens[count] = {
      text = line:sub(from, to), row = row, from = from - 1, to = to, word = word,
      gap = line:sub(previous_end + 1, from - 1), first = count == first, last = false,
    }
    previous_end = to
    from = line:find("%S", to + 1)
  end
  if count >= first then
    tokens[count].last = true
  end
end

function M.read(lines, skipped)
  local tokens = {}
  for row, line in ipairs(lines) do
    if not (skipped and skipped[row]) then
      read_line(line, row, tokens)
    end
  end
  return tokens
end

function M.in_rows(tokens, rows)
  local found = {}
  for _, token in ipairs(tokens) do
    if token.row >= rows.first and token.row <= rows.last then
      found[#found + 1] = token
    end
  end
  return found
end

local function number_texts(old, new)
  local ids, counts, last_id = {}, {}, 0
  for side, tokens in ipairs({ old, new }) do
    for _, token in ipairs(tokens) do
      local count = counts[token.text]
      if not count then
        count = { 0, 0 }
        last_id = last_id + 1
        counts[token.text], ids[token.text] = count, last_id
      end
      count[side] = count[side] + 1
    end
  end
  return ids, counts
end

function M.weigh(old, new)
  local ids, counts = number_texts(old, new)
  for _, tokens in ipairs({ old, new }) do
    for _, token in ipairs(tokens) do
      local text = token.text
      token.id = ids[text]
      if token.word then
        token.weight = weights.common + weights.rare / math.max(counts[text][1], counts[text][2])
          + weights.length * math.min(#text, full_length) / full_length
      else
        token.weight = weights.mark * #text
      end
    end
  end
end

function M.squeeze(line)
  return (line:gsub("%s+", ""))
end

function M.words(text)
  return text:gmatch("[%w_\128-\255]+")
end

function M.has_word(text)
  return text:find("[%w_\128-\255]") ~= nil
end

return M
