local occurrences = require("occurrences")

local api = vim.api
local M = {}

vim.opt.rtp:append(vim.fn.stdpath("data") .. "/site")

local marks = { ["‹"] = "\1", ["›"] = "\2", ["«"] = "\3", ["»"] = "\4", ["×"] = "\5" }

local function read_sample(sample)
  local lines, places, empty = {}, {}, {}
  for mark, byte in pairs(marks) do
    sample = sample:gsub(mark, byte)
  end
  sample = sample:gsub("%s+$", "")
  for row, line in ipairs(vim.split(vim.text.indent(0, sample), "\n")) do
    local plain = ""
    for text, mark in line:gmatch("([^\1-\5]*)([\1-\5]?)") do
      if mark == "\2" or mark == "\4" then
        table.insert(places, { row = row - 1, column = #plain, end_column = #plain + #text, write = mark == "\4" })
      end
      plain = plain .. text
      if mark == "\5" then
        table.insert(empty, { row = row - 1, column = #plain })
      end
    end
    lines[row] = plain
  end
  return lines, places, empty
end

local function write_sample(lines, places)
  lines = vim.list_slice(lines)
  for index = #places, 1, -1 do
    local place = places[index]
    local line = lines[place.row + 1]
    local name = line:sub(place.column + 1, place.end_column)
    lines[place.row + 1] = ("%s%s%s"):format(
      line:sub(1, place.column), place.write and "«" .. name .. "»" or "‹" .. name .. "›", line:sub(place.end_column + 1)
    )
  end
  return table.concat(lines, "\n")
end

function M.open_buffer(language, lines)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.o.eventignore = "all"
  vim.bo[buf].filetype = language
  vim.o.eventignore = ""
  return buf
end

function M.require_parser(language)
  assert(vim.treesitter.language.add(language), "the parser is not installed: " .. language)
end

local function compare(lines, expected, found, row, column)
  local wanted, got = write_sample(lines, expected), write_sample(lines, found)
  if wanted ~= got then
    error(("line %d, column %d, expected\n%s\ngot\n%s"):format(row + 1, column + 1, wanted, got), 0)
  end
end

function M.check(language, ...)
  M.require_parser(language)
  for _, sample in ipairs({ ... }) do
    local lines, places, empty = read_sample(sample)
    assert(#places + #empty > 0, "nothing is marked in the sample")
    local buf = M.open_buffer(language, lines)
    for _, place in ipairs(places) do
      compare(lines, places, occurrences.find(buf, place.row, place.column), place.row, place.column)
      compare(lines, places, occurrences.find(buf, place.row, place.end_column - 1), place.row, place.end_column - 1)
    end
    for _, place in ipairs(empty) do
      compare(lines, {}, occurrences.find(buf, place.row, place.column), place.row, place.column)
    end
    api.nvim_buf_delete(buf, { force = true })
  end
end

return M
