local M = {}

local function tokens_in(span, tokens)
  local found = {}
  for _, token in ipairs(tokens) do
    if token.row == span.row and token.from >= span.from and token.to <= span.to then
      found[#found + 1] = token
    end
  end
  return found
end

local function changed_end(group, side)
  local spans, tokens = group.words[side], group.tokens[side]
  local span, token = spans[#spans], tokens[#tokens]
  return span and span.row == token.row and span.to == token.to and tokens_in(span, tokens) or {}
end

local function changed_start(group, side)
  local spans, tokens = group.words[side], group.tokens[side]
  local span, token = spans[1], tokens[1]
  return span and span.row == token.row and span.from == token.from and tokens_in(span, tokens) or {}
end

local function shares_words(left, right, left_skipped, right_skipped, size)
  local telling = size == #left or size == #right
  for offset = 1, size do
    if left[left_skipped + offset].text ~= right[right_skipped + offset].text then
      return false
    end
    telling = telling or left[left_skipped + offset].word
  end
  return telling
end

local function longest_shared(left, right)
  local best = { size = 0 }
  for _, left_end in ipairs({ #left, 0 }) do
    for _, right_end in ipairs({ 0, #right }) do
      for size = math.min(#left, #right), best.size + 1, -1 do
        local left_skipped, right_skipped = math.max(left_end - size, 0), math.max(right_end - size, 0)
        if shares_words(left, right, left_skipped, right_skipped, size) then
          best = { size = size, left_skipped = left_skipped, right_skipped = right_skipped }
          break
        end
      end
    end
  end
  return best
end

local function clear_shared(spans, tokens, skipped, size)
  for index, span in ipairs(spans) do
    if span.row == tokens[1].row and span.from == tokens[1].from then
      if size == #tokens then
        table.remove(spans, index)
      elseif skipped == 0 then
        span.from = tokens[size + 1].from
      else
        span.to = tokens[skipped].to
      end
      return
    end
  end
end

local function clear_moved(before, side, after, other)
  local left, right = changed_end(before, side), changed_start(after, other)
  local shared = longest_shared(left, right)
  if shared.size > 0 then
    clear_shared(before.words[side], left, shared.left_skipped, shared.size)
    clear_shared(after.words[other], right, shared.right_skipped, shared.size)
    before.words.kept[side][left[1].row], after.words.kept[other][right[1].row] = true, true
  end
end

function M.join(before, after)
  clear_moved(before, "old", after, "new")
  clear_moved(before, "new", after, "old")
end

return M
