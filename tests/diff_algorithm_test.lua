local align = require("diff.algorithm.align")
local brackets = require("diff.algorithm.brackets")
local code_diff = require("diff.algorithm")
local helpers = require("helpers")
local tokens = require("diff.algorithm.tokens")
local word_changes = require("diff.algorithm.word_changes")
local tests = {}

local function numbers(count)
  local lines = {}
  for index = 1, count do
    lines[index] = ("value_%d = load(%d)"):format(index, index)
  end
  return lines
end

local function plain(hunks)
  return vim.tbl_map(function(hunk)
    return { hunk[1], hunk[2], hunk[3], hunk[4] }
  end, hunks)
end

tests["equal files have no hunks"] = function()
  helpers.equal({}, code_diff.hunks(numbers(20), numbers(20)))
end

tests["an added line is one hunk without old lines"] = function()
  local old, new = numbers(10), numbers(10)
  table.insert(new, 5, "inserted = true")
  helpers.equal({ { 4, 0, 5, 1 } }, plain(code_diff.hunks(old, new)))
end

tests["a removed line is one hunk without new lines"] = function()
  local old, new = numbers(10), numbers(10)
  table.remove(new, 3)
  helpers.equal({ { 3, 1, 2, 0 } }, plain(code_diff.hunks(old, new)))
end

tests["a changed word is marked inside the line"] = function()
  local hunks = code_diff.hunks({ "return total + first_tax(order)" }, { "return total + second_tax(order)" })
  helpers.equal({ { 1, 1, 1, 1 } }, plain(hunks))
  helpers.equal({ 15, 24 }, { hunks[1].words.old[1].from, hunks[1].words.old[1].to })
  helpers.equal({ 15, 25 }, { hunks[1].words.new[1].from, hunks[1].words.new[1].to })
end

tests["spacing is reported unless it is ignored"] = function()
  local old, new = { "a = 1", "b = 2" }, { "a  = 1", "b = 2" }
  helpers.equal("spacing", code_diff.hunks(old, new)[1][5])
  helpers.equal({}, code_diff.hunks(old, new, nil, true))
end

tests["a moved function is found in both places"] = function()
  local body = {
    "local function render_invoice(invoice, currency)", "  local total = 0", "  for _, position in ipairs(invoice.positions) do",
    "    total = total + position.price * position.quantity", "  end", "  return currency .. format_amount(total)", "end",
  }
  local blocks = code_diff.moved({
    { old = body, new = {}, old_path = "a.lua", new_path = "a.lua", old_start = 10, new_start = 9 },
    { old = {}, new = body, old_path = "b.lua", new_path = "b.lua", old_start = 40, new_start = 41 },
  })
  helpers.equal(1, #blocks)
  helpers.equal({ path = "a.lua", lnum = 10, count = 7 }, blocks[1].base)
  helpers.equal({ path = "b.lua", lnum = 41, count = 7 }, blocks[1].target)
end

local function texts(list)
  return vim.tbl_map(function(token)
    return token.text
  end, list)
end

tests["a line is split into words, numbers and operators"] = function()
  helpers.equal({ "total", "+=", "1.5", "*", "@rate", "2026-12-31" }, texts(tokens.read({ "total += 1.5 * @rate", "2026-12-31" })))
  local read = tokens.read({ "  zażółć(x)", "", "end" }, { [3] = true })
  helpers.equal({ "zażółć", "(", "x", ")" }, texts(read))
  helpers.equal({ 2, true, false }, { read[1].from, read[1].first, read[1].last })
  helpers.equal({ false, true }, { read[4].first, read[4].last })
end

tests["closing rows are matched with their opening rows"] = function()
  local opening, closing = brackets.match_rows({ "call({", "  a[1],", "})", "}", "f(", ")" }, { [4] = true })
  helpers.equal({ [3] = 1, [6] = 5 }, opening)
  helpers.equal({ [1] = 3, [5] = 6 }, closing)
end

tests["nesting counts unclosed and unopened brackets"] = function()
  local lines = { "f(a, {", "})", "}" }
  helpers.equal({ 2, 0 }, { brackets.nesting(lines, 1, 1) })
  helpers.equal({ 0, 0 }, { brackets.nesting(lines, 1, 2) })
  helpers.equal({ -1, -1 }, { brackets.nesting(lines, 3, 3) })
end

local function compare_words(old_line, new_line)
  local old, new = tokens.read({ old_line }), tokens.read({ new_line })
  tokens.weigh(old, new)
  local words, share = word_changes.compare(old, new)
  local function marked(spans, line)
    return vim.tbl_map(function(span)
      return span.kind .. ": " .. line:sub(span.from + 1, span.to)
    end, spans)
  end
  return marked(words.old, old_line), marked(words.new, new_line), share, words
end

tests["an added argument keeps the call around it"] = function()
  local old, new, share = compare_words("send(name, load(id))", "send(name, load(id, now))")
  helpers.equal({ {}, { "added: , now" } }, { old, new })
  assert(share > 0.8 and share < 1, share)
end

tests["a comma inside a quoted text does not split it"] = function()
  local old, new = compare_words('print("one, two", x)', 'print("one, two", y)')
  helpers.equal({ { "change: x" }, { "change: y" } }, { old, new })
end

tests["changed spacing between kept words is reported"] = function()
  local old, new, _, words = compare_words("a = b", "a  = b")
  helpers.equal({ {}, {}, 1 }, { old, new, #words.gaps })
  helpers.equal({ " ", "  " }, { words.gaps[1][1].gap, words.gaps[1][2].gap })
end

local function aligned(old, new, cells)
  local groups, skipped = align.align({ lines = old }, { lines = new }, { cells = cells or 100000 })
  return vim.tbl_map(function(group)
    return { group.old.first, group.old.last, group.new.first, group.new.last }
  end, groups), skipped
end

tests["a line broken into two is one group"] = function()
  local old = { "local result = compute_total(order, client)", "return cache.invoice" }
  local new = { "local result =", "  compute_total(order, client)", "return cache.invoices" }
  helpers.equal({ { 1, 1, 1, 2 }, { 2, 2, 3, 3 } }, (aligned(old, new)))
end

tests["alignment stops when the budget is too small"] = function()
  local groups, skipped = aligned({ "a = b" }, { "a = c" }, 8)
  helpers.equal({ {}, true }, { groups, skipped })
end

tests["a closing bracket follows the block it closes"] = function()
  local old = { "if one then {", "  first()", "}" }
  local new = { "if one then {", "  first()", "}", "if two then {", "  second()", "}" }
  helpers.equal({ { 3, 0, 4, 3 } }, plain(code_diff.hunks(old, new)))
end

tests["moved lines are left out of the comparison"] = function()
  local old, new = numbers(6), numbers(6)
  new[2] = "moved = here()"
  helpers.equal({ { 2, 1, 1, 0 }, { 2, 0, 2, 1 } }, plain(code_diff.hunks(old, new, { old = {}, new = { [2] = true } })))
end

tests["empty files are compared"] = function()
  helpers.equal({}, code_diff.hunks({}, {}))
  helpers.equal({ { 0, 0, 1, 2 } }, plain(code_diff.hunks({}, { "a", "b" })))
  helpers.equal({ { 1, 2, 0, 0 } }, plain(code_diff.hunks({ "a", "b" }, {})))
  helpers.equal({}, code_diff.moved({}))
end

tests["spaces are read as runs"] = function()
  helpers.equal({ [1] = { from = 0, text = "  " }, [2] = { from = 3, text = "\t" } }, code_diff.space_runs("  a\tb"))
  helpers.equal(2, code_diff.shared_start("  \t", "   "))
end

local function random_source(seed)
  local state = seed
  return function(limit)
    state = (state * 1103515245 + 12345) % 2147483648
    return math.floor(state / 65536) % limit + 1
  end
end

local names = { "total", "price", "order", "client", "invoice", "amount", "result", "cache" }
local templates = {
  "local %s = load(%s, %d)", "if %s > %s + %d then", "  return %s.%s[%d]", "end", "", "%s = %s * %d", "  call(%s, { %s = %d })", "}",
}

local function random_lines(random, count)
  local lines = {}
  for index = 1, count do
    lines[index] = templates[random(#templates)]:format(names[random(#names)], names[random(#names)], random(9))
  end
  return lines
end

local function mutated(random, lines)
  local copy = vim.deepcopy(lines)
  for _ = 1, random(8) do
    local kind, at = random(5), random(#copy)
    if kind == 1 then
      table.remove(copy, at)
    elseif kind == 2 then
      table.insert(copy, at, random_lines(random, 1)[1])
    elseif kind == 3 then
      copy[at] = copy[at]:gsub("%w+", names[random(#names)], 1)
    elseif kind == 4 then
      copy[at] = "  " .. copy[at]
    else
      local count = math.min(random(9), #copy - at + 1)
      local block = vim.list_slice(copy, at, at + count - 1)
      for _ = 1, count do
        table.remove(copy, at)
      end
      local to = random(#copy + 1)
      for offset, line in ipairs(block) do
        table.insert(copy, to + offset - 1, line)
      end
    end
  end
  return copy
end

local function ordered(value)
  if type(value) ~= "table" then
    return tostring(value)
  end
  local parts = {}
  for key, item in pairs(value) do
    if key ~= "token" then
      parts[#parts + 1] = tostring(key) .. "=" .. ordered(item)
    end
  end
  table.sort(parts)
  return "{" .. table.concat(parts, ",") .. "}"
end

tests["results for random edits do not change"] = function()
  local parts = {}
  for seed = 1, 400 do
    local random = random_source(seed)
    local old = random_lines(random, 10 + random(60))
    local new = mutated(random, old)
    parts[#parts + 1] = ordered(code_diff.hunks(old, new, nil, seed % 2 == 0))
    local region = { old = old, new = new, old_path = "a", new_path = "a", old_start = 1, new_start = 1 }
    local blocks = vim.tbl_map(function(block)
      return { base = block.base, target = block.target, pairs = block.pairs, words = block.words }
    end, code_diff.moved({ region }))
    parts[#parts + 1] = ordered(blocks)
  end
  helpers.equal("5cf07c2a01f829a13a35ffb2c0bfcf5943226ac7850aa0d56dc38325ab917acc", vim.fn.sha256(table.concat(parts, "\n")))
end

return tests
