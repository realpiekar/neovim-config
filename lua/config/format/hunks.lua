local M = {}

local wordless = "-"

local function words_of(lines)
  local words, owners = {}, {}
  local function add(word, lnum)
    words[#words + 1], owners[#owners + 1] = word, lnum
  end
  for lnum, line in ipairs(lines) do
    for word in line:gmatch("[%w\128-\255]+") do
      add(word, lnum)
    end
    if owners[#owners] ~= lnum and line:find("%S") then
      add(wordless, lnum)
    end
  end
  return words, owners
end

local function each_shared_word(old, new, visit)
  local old_next, new_next = 1, 1
  local function pass_shared(old_stop)
    for index = old_next, old_stop do
      visit(index, index - old_next + new_next)
    end
  end
  local hunks = vim.text.diff(table.concat(old, "\n") .. "\n", table.concat(new, "\n") .. "\n", {
    result_type = "indices", algorithm = "histogram",
  })
  for _, hunk in ipairs(hunks) do
    local start, count, new_start, new_count = unpack(hunk)
    pass_shared(count == 0 and start or start - 1)
    old_next = (count == 0 and start + 1 or start) + count
    new_next = (new_count == 0 and new_start + 1 or new_start) + new_count
  end
  pass_shared(#old)
end

local function groups_with_same_words(lines, formatted)
  local groups = {}
  local old_words, old_owners = words_of(lines)
  local new_words, new_owners = words_of(formatted)
  each_shared_word(old_words, new_words, function(old_index, new_index)
    local old, new, last = old_owners[old_index], new_owners[new_index], groups[#groups]
    if last and (old <= last.old_last or new <= last.new_last) then
      last.old_last, last.new_last = math.max(last.old_last, old), math.max(last.new_last, new)
    else
      groups[#groups + 1] = { old_first = old, old_last = old, new_first = new, new_last = new }
    end
  end)
  return groups
end

local function without_shared_ends(lines, formatted, hunk)
  local first, last, new_first, new_last = unpack(hunk)
  while first <= last and new_first <= new_last and lines[first] == formatted[new_first] do
    first, new_first = first + 1, new_first + 1
  end
  while first <= last and new_first <= new_last and lines[last] == formatted[new_last] do
    last, new_last = last - 1, new_last - 1
  end
  local count, new_count = last - first + 1, new_last - new_first + 1
  return { count == 0 and first - 1 or first, count, new_count == 0 and new_first - 1 or new_first, new_count }
end

function M.between(lines, formatted)
  local hunks, hunk, old_next, new_next = {}, nil, 1, 1
  local function pass(old_last, new_last)
    local old, new = vim.list_slice(lines, old_next, old_last), vim.list_slice(formatted, new_next, new_last)
    if #old + #new == 0 then
      return
    elseif vim.deep_equal(old, new) then
      hunk = nil
    elseif hunk then
      hunk[2], hunk[4] = old_last, new_last
    else
      hunk = { old_next, old_last, new_next, new_last }
      hunks[#hunks + 1] = hunk
    end
    old_next, new_next = old_last + 1, new_last + 1
  end
  for _, group in ipairs(groups_with_same_words(lines, formatted)) do
    pass(group.old_first - 1, group.new_first - 1)
    pass(group.old_last, group.new_last)
  end
  pass(#lines, #formatted)
  return vim.tbl_map(function(found)
    return without_shared_ends(lines, formatted, found)
  end, hunks)
end

return M
