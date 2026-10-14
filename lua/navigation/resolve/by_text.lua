local candidates = require("navigation.resolve.candidates")
local language_traits = require("navigation.language_traits")
local rank = require("navigation.resolve.rank")
local symbols = require("symbols")

local M = {}

local declaring_words = {
  class = true, const = true, def = true, enum = true, fn = true, func = true, ["function"] = true, interface = true, let = true,
  ["local"] = true, module = true, object = true, protocol = true, resource = true, struct = true, trait = true, type = true,
  val = true, var = true,
}

function M.definitions(root, path, text, language, opts)
  local found = vim.tbl_filter(function(definition)
    return not language or language_traits.are_related(language, definition.language)
  end, symbols.find(text, vim.tbl_extend("error", { root = root }, opts or {})))
  local ordered = rank.order(path, rank.with_tier(found, function(definition)
    return rank.tier_by_place({ path = path }, definition)
  end))
  return { name = text, best = ordered[1] and rank.best(ordered) or {}, all = ordered, is_local = false }
end

function M.top_level(found)
  return vim.iter(found.all):find(function(definition)
    return definition.container == ""
  end)
end

local function first_line(lines, pattern, is_wanted)
  for index, line in ipairs(lines) do
    local before, first, last = line:match(pattern)
    if first and is_wanted(before) then
      return index - 1, first - 1, last - 1
    end
  end
end

local function follows_declaring_word(before)
  return declaring_words[before:match("(%a+)%s+$") or ""] == true
end

local function starts_the_line(before)
  return not before:find("%S")
end

function M.declared_in_lines(lines, path, text)
  local name = "^(.-)%f[%w_]()" .. vim.pesc(text) .. "()"
  local row, column, end_column = first_line(lines, name .. "%f[^%w_]", follows_declaring_word)
  if not row then
    row, column, end_column = first_line(lines, name .. "%s*[:=]", starts_the_line)
  end
  local place = row and candidates.at(path, row, column, end_column, { name = text, tier = rank.SAME_FILE, is_here = true })
  return { name = text, best = { place }, all = { place }, is_local = false }
end

return M
