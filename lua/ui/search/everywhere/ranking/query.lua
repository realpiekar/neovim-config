local flags = require("ui.search.everywhere.ranking.list").flags
local M = {}

local function describe(word)
  local term = { negated = word:sub(1, 1) == "!" and #word > 1 }
  word = term.negated and word:sub(2) or word
  term.literal = term.negated or word:sub(1, 1) == "'" and #word > 1
  word = word:gsub("^'(.)", "%1")
  term.head = word:sub(1, 1) == "^" and #word > 1
  word = term.head and word:sub(2) or word
  term.tail = word:sub(-1) == "$" and #word > 1
  word = term.tail and word:sub(1, -2) or word
  term.text = word:lower()
  term.letters = flags(term.text, 1, #term.text)
  term.folder, term.base = term.text:match("^(.+)/([^/]*)$")
  term.base_letters = term.base and flags(term.base, 1, #term.base)
  return term
end

local function split_place(text)
  local rest, line, column = text:match("^(.-):(%d*):?(%d*):?%s*$")
  if rest and rest ~= "" and not rest:find("%s$") then
    return rest, tonumber(line), tonumber(column)
  end
  return text
end

local function relative(text, root)
  if root and vim.startswith(text, root .. "/") then
    text = text:sub(#root + 2)
  end
  return (text:gsub("^%./", ""))
end

local function spelled(terms)
  local wanted = vim.tbl_filter(function(term)
    return not term.negated
  end, terms)
  return #wanted > 1 and table.concat(vim.tbl_map(function(term)
    return term.text
  end, wanted)) or nil
end

local function mark_repeated(terms)
  for _, term in ipairs(terms) do
    term.repeated = vim.iter(terms):any(function(other)
      return other ~= term and #other.text > #term.text and other.text:find(term.text, 1, true) ~= nil
    end)
  end
end

function M.parse(text, root)
  local rest, line, column = split_place(vim.trim(text))
  local terms, either = {}, false
  for word in relative(rest, root):gmatch("%S+") do
    if word == "|" then
      either = #terms > 0
    else
      local term = describe(word)
      if either then
        term.other = table.remove(terms)
      end
      table.insert(terms, term)
      either = false
    end
  end
  mark_repeated(terms)
  return { terms = terms, spelled = spelled(terms), line = line, column = column }
end

return M
