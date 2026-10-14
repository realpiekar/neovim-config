local word_set = require("occurrences.word_set")

local fn = vim.fn
local M = {}

local longest_check_ns = 30 * 1000 * 1000
local word_start, word_before, word_after = vim.regex([[^\k]]), vim.regex([[\k*$]]), vim.regex([[^\k\+]])

local comment_groups = word_set("Comment SpecialComment")
local language_groups = word_set([[
  Boolean Character Comment Conditional Define Exception Include Keyword Label Operator PreCondit Repeat
  SpecialComment Statement StorageClass String Structure Todo Typedef
  groovyConstant groovyJDKBuiltin groovyType hclBlockType hclValueNull javaConstant javaScriptIdentifier javaType
  jsonNull ktConstant phpType protoType rubyPseudoVariable terraType typescriptCastKeyword typescriptPredefinedType
  yamlBool yamlNull zshTypes
]])

local function belongs(groups, id)
  return groups[fn.synIDattr(id, "name")] or groups[fn.synIDattr(fn.synIDtrans(id), "name")]
end

local function is_name(row, column)
  local ids = fn.synstack(row + 1, column + 1)
  return not (ids[1] and belongs(language_groups, ids[#ids])) and not vim.iter(ids):any(function(id)
    return belongs(comment_groups, id)
  end)
end

local function word_at(line, column)
  local _, length = word_after:match_str(line:sub(column + 1))
  if length then
    local first = word_before:match_str(line:sub(1, column))
    return line:sub(first + 1, column + length), first
  end
end

local function whole_words(buf, word)
  local pattern, found = vim.regex([[\V\<]] .. fn.escape(word, "\\") .. [[\>]]), {}
  for row = 0, vim.api.nvim_buf_line_count(buf) - 1 do
    local searched = 0
    local first, last = pattern:match_line(buf, row)
    while first do
      table.insert(found, { row = row, column = searched + first, end_column = searched + last, write = false })
      searched = searched + last
      first, last = pattern:match_line(buf, row, searched)
    end
  end
  return found
end

local function index_at(places, row, column)
  for index, place in ipairs(places) do
    if place.row == row and place.column == column then
      return index
    end
  end
end

local function without_comments_and_strings(places, here)
  local rejected, deadline = {}, vim.uv.hrtime() + longest_check_ns
  for distance = 1, #places do
    if vim.uv.hrtime() > deadline then
      break
    end
    for _, index in ipairs({ here - distance, here + distance }) do
      local place = places[index]
      rejected[index] = place and not is_name(place.row, place.column)
    end
  end
  local kept = {}
  for index, place in ipairs(places) do
    if not rejected[index] then
      table.insert(kept, place)
    end
  end
  return kept
end

function M.word_column(line, column)
  if column == 0 or word_start:match_str(line:sub(column + 1)) then
    return column
  end
  return column - 1 + vim.str_utf_start(line, column)
end

function M.find(buf, row, column)
  return vim.api.nvim_buf_call(buf, function()
    local word, first = word_at(fn.getline(row + 1), column)
    if not word or word:find("^%d") or not is_name(row, column) then
      return {}
    end
    local places = whole_words(buf, word)
    local here = index_at(places, row, first)
    return here and without_comments_and_strings(places, here) or {}
  end)
end

return M
