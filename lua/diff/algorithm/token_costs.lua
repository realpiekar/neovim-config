local ffi = require("ffi")
local brackets = require("diff.algorithm.brackets")
local M = {}

local closer_of, closers = brackets.closer_of, brackets.closers
local cut_costs = { item = 0.16, space = 0.18, mark = 0.2, call = 0.25, member = 0.32, name = 0.35 }

local quotes = { ['"'] = true, ["'"] = true, ["`"] = true }
local separators = { [","] = true, [";"] = true, ["||"] = true, ["&&"] = true }
local member_marks = { ["."] = true, ["::"] = true, ["?."] = true }

local token_infos = ffi.typeof("struct { double weight, cut; int32_t id, opens, closes, level; bool first, last, quoted; }[?]")

local function closing_quote(tokens, open)
  local row, text = tokens[open].row, tokens[open].text
  for index = open + 1, #tokens do
    local token, after = tokens[index], tokens[index + 1]
    if token.row ~= row then
      return nil
    end
    local escaped = token.gap == "" and tokens[index - 1].text == "\\"
    local apostrophe = after and after.word and after.gap == "" and not after.first
    if token.text == text and not escaped and not apostrophe then
      return index
    end
  end
end

local function find_enclosures(tokens)
  local found, quoted, open, quote = {}, {}, {}, nil
  for index, token in ipairs(tokens) do
    local text = token.text
    if quote and index == quote.close then
      found[#found + 1] = { open = quote.open, close = index, called = false }
      while #open > quote.depth do
        open[#open] = nil
      end
      quote = nil
    else
      quoted[index] = quote ~= nil
      local close = not quote and quotes[text] and closing_quote(tokens, index)
      if close then
        quote = { open = index, close = close, depth = #open }
      elseif closer_of[text] then
        open[#open + 1] = index
      elseif closers[text] and #open > (quote and quote.depth or 0) and closer_of[tokens[open[#open]].text] == text then
        found[#found + 1] = { open = open[#open], close = index, called = false }
        open[#open] = nil
      end
    end
  end
  return found, quoted
end

local function cut_cost(tokens, index, infos)
  local token, before = tokens[index], tokens[index - 1]
  if token.first then
    return 0
  elseif separators[token.text] or separators[before.text] then
    return cut_costs.item
  elseif token.gap ~= "" then
    return cut_costs.space
  elseif infos[index - 1].opens > 0 or infos[index].closes > 0 or closer_of[before.text] then
    return cut_costs.item
  elseif infos[index].opens > 0 then
    return cut_costs.call
  elseif member_marks[token.text] and not token.last then
    return cut_costs.member
  elseif member_marks[before.text] then
    return cut_costs.name
  end
  return cut_costs.mark
end

local function called_name(tokens, open)
  local token, before = tokens[open], tokens[open - 1]
  return closer_of[token.text] and not token.first and token.gap == "" and before.word and before.id
end

function M.describe(tokens)
  local infos = token_infos(#tokens + 2)
  local enclosures, quoted = find_enclosures(tokens)
  for number, enclosure in ipairs(enclosures) do
    infos[enclosure.open].opens, infos[enclosure.close].closes = number, number
    enclosure.called = called_name(tokens, enclosure.open)
  end
  local level = 0
  for index, token in ipairs(tokens) do
    local info = infos[index]
    level = level + (info.opens > 0 and 1 or info.closes > 0 and -1 or 0)
    info.level = token.word and level or -1
    info.id, info.weight, info.quoted = token.id, token.weight, quoted[index] or false
    info.first, info.last = token.first, token.last
    info.cut = cut_cost(tokens, index, infos)
  end
  return infos, enclosures
end

return M
