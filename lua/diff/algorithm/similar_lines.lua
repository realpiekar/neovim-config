local tokens = require("diff.algorithm.tokens")
local word_changes = require("diff.algorithm.word_changes")
local M = {}

local max_cells = 2500
local min_similarity = 0.65
local skip_old, skip_new, pair = 1, 2, 3

local function split_rows(list)
  local rows, row = {}, nil
  for _, token in ipairs(list) do
    if not row or row.number ~= token.row then
      row = { number = token.row, tokens = {} }
      rows[#rows + 1] = row
    end
    row.tokens[#row.tokens + 1] = token
  end
  return rows
end

local function count_letter_pairs(row)
  row.letter_pairs, row.total = {}, 0
  for _, token in ipairs(row.tokens) do
    if token.word then
      local text = token.text:lower():gsub("[^%w\128-\255]", "")
      local count = math.max(#text - 1, 1)
      for at = 1, count do
        local letters = text:sub(at, at + 1)
        row.letter_pairs[letters] = (row.letter_pairs[letters] or 0) + 1
      end
      row.total = row.total + count
    end
  end
end

local function similarity(old, new)
  local both = old.total + new.total
  if 2 * math.min(old.total, new.total) <= min_similarity * both then
    return 0
  end
  local shared = 0
  for letters, count in pairs(old.letter_pairs) do
    shared = shared + math.min(count, new.letter_pairs[letters] or 0)
  end
  return 2 * shared / both
end

local function choose_steps(old_rows, new_rows)
  local steps, above = {}, {}
  for j = 0, #new_rows do
    above[j] = 0
  end
  for i, old in ipairs(old_rows) do
    local current = { [0] = 0 }
    steps[i] = {}
    for j, new in ipairs(new_rows) do
      local gain = similarity(old, new) - min_similarity
      local score, step = above[j], skip_old
      if current[j - 1] > score then
        score, step = current[j - 1], skip_new
      end
      if gain >= 0 and above[j - 1] + gain >= score then
        score, step = above[j - 1] + gain, pair
      end
      current[j], steps[i][j] = score, step
    end
    above = current
  end
  return steps
end

local function pair_group(old, new, min_share)
  tokens.weigh(old.tokens, new.tokens)
  local words, share = word_changes.compare(old.tokens, new.tokens)
  return {
    old = { first = old.number, last = old.number }, new = { first = new.number, last = new.number },
    words = words, share = math.max(share, min_share), tokens = { old = old.tokens, new = new.tokens },
  }
end

function M.find(old_tokens, new_tokens, min_share)
  local old_rows, new_rows = split_rows(old_tokens), split_rows(new_tokens)
  local groups = {}
  if #old_rows * #new_rows > max_cells then
    return groups
  end
  vim.tbl_map(count_letter_pairs, old_rows)
  vim.tbl_map(count_letter_pairs, new_rows)
  local steps = choose_steps(old_rows, new_rows)
  local i, j = #old_rows, #new_rows
  while i > 0 and j > 0 do
    local step = steps[i][j]
    if step == pair then
      table.insert(groups, 1, pair_group(old_rows[i], new_rows[j], min_share))
    end
    if step ~= skip_new then
      i = i - 1
    end
    if step ~= skip_old then
      j = j - 1
    end
  end
  return groups
end

return M
