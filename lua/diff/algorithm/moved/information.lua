local tokens = require("diff.algorithm.tokens")
local M = {}

local sides = { "old", "new" }
local chance_bits = 2.5
local pool_lines = 200
local max_word_bits = 12
local max_sampled_lines = 40

local function log2(value)
  return math.log(value) / math.log(2)
end

local function distinct_words(text)
  local words, seen = {}, {}
  for word in tokens.words(text) do
    if not seen[word] then
      seen[word] = true
      words[#words + 1] = word
    end
  end
  return words
end

local function index_words(lines, lines_with)
  for _, line in ipairs(lines) do
    for _, word in ipairs(distinct_words(line)) do
      local found = lines_with[word]
      if found then
        found[#found + 1] = line
      else
        lines_with[word] = { line }
      end
    end
  end
end

local function region_file(region)
  return region.new_path or region.old_path
end

local function count_open(items, side, open)
  for _, item in ipairs(items) do
    if not item.settled and item.text ~= "" then
      for _, scope in ipairs({ "all", item.region, region_file(item.region) }) do
        open[scope] = open[scope] or { old = 0, new = 0 }
        open[scope][side] = open[scope][side] + 1
      end
    end
  end
end

function M.measure(regions, removed, added, pause)
  local known = { lines_with = { old = {}, new = {} }, total = 0, bits = {}, open = { all = { old = 0, new = 0 } } }
  for _, side in ipairs(sides) do
    local count = 0
    for _, region in ipairs(regions) do
      pause()
      count = count + #region[side]
      index_words(region[side], known.lines_with[side])
    end
    known.total = math.max(known.total, count)
  end
  count_open(removed, "old", known.open)
  count_open(added, "new", known.open)
  return known
end

local function surprise(known, others, prior)
  return log2((known.total + pool_lines) / (others + pool_lines * 2 ^ -prior))
end

local function has_all(line, words)
  for _, word in ipairs(words) do
    if not line:find(word, 1, true) then
      return false
    end
  end
  return true
end

local function estimate_lines_with_all(words, lines)
  local sampled, found = math.min(#lines, max_sampled_lines), 0
  for index = 1, sampled do
    if has_all(lines[index], words) then
      found = found + 1
    end
  end
  return sampled > 0 and found * #lines / sampled or 0
end

local function measure_line(known, text)
  local words = distinct_words(text)
  if #words == 0 then
    return 0
  end
  local bits, rarest = 0, {}
  for _, word in ipairs(words) do
    local count = 1
    for _, side in ipairs(sides) do
      local lines = known.lines_with[side][word] or {}
      count = math.max(count, #lines)
      if not rarest[side] or #lines < #rarest[side] then
        rarest[side] = lines
      end
    end
    bits = bits + surprise(known, count - 1, math.min(#word, max_word_bits))
  end
  local count = math.max(1, estimate_lines_with_all(words, rarest.old), estimate_lines_with_all(words, rarest.new))
  return surprise(known, count - 1, bits)
end

function M.line_bits(known, text)
  local bits = known.bits[text]
  if not bits then
    bits = measure_line(known, text)
    known.bits[text] = bits
  end
  return bits
end

function M.needed_bits(known, old, new)
  local scope = "all"
  if old.region == new.region then
    scope = old.region
  elseif region_file(old.region) == region_file(new.region) then
    scope = region_file(old.region)
  end
  local open = known.open[scope]
  return chance_bits + log2(math.max(open.old, 1) * math.max(open.new, 1))
end

return M
