local word_pairs = require("diff.algorithm.word_pairs")
local M = {}

local function link_tokens(tokens)
  local previous
  for _, token in ipairs(tokens) do
    token.previous = previous
    previous = token
  end
end

local function add_weights(total, tokens)
  for _, token in ipairs(tokens) do
    total = total + token.weight
  end
  return total
end

local function add_spans(spans, tokens, first, last, kind)
  local span
  for index = first, last do
    local token = tokens[index]
    if span and span.row == token.row then
      span.to = token.to
    else
      span = { row = token.row, from = token.from, to = token.to, kind = kind }
      spans[#spans + 1] = span
    end
  end
end

local function keep_pair(words, old, new)
  words.kept.old[old.row], words.kept.new[new.row] = true, true
  if old.gap ~= new.gap and old.first == new.first then
    words.gaps = words.gaps or {}
    table.insert(words.gaps, { old, new })
  end
end

function M.compare(old, new)
  local partner = word_pairs.find(old, new)
  link_tokens(old)
  link_tokens(new)
  local words = { old = {}, new = {}, kept = { old = {}, new = {} } }
  local total, kept = add_weights(add_weights(0, old), new), 0
  local i, j = 1, 1
  while i <= #old or j <= #new do
    local old_start, new_start = i, j
    while i <= #old and not partner[i] do
      i = i + 1
    end
    j = partner[i] or #new + 1
    add_spans(words.old, old, old_start, i - 1, j > new_start and "change" or "removed")
    add_spans(words.new, new, new_start, j - 1, i > old_start and "change" or "added")
    if i <= #old then
      kept = kept + old[i].weight + new[j].weight
      keep_pair(words, old[i], new[j])
      i, j = i + 1, j + 1
    end
  end
  return words, total > 0 and kept / total or 0
end

return M
