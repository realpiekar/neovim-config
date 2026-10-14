local M = {}

local reset, mark = "\27[0m", "\27[38;5;1m"
local place_and_text = "^%Z+%z\27%[0m(%d+)\27%[0m:\27%[0m(%d+)\27%[0m:(.*)$"

M.flags = {
  "--null", "--line-number", "--column", "--no-heading", "--with-filename", "--color=always",
  "--colors=path:none", "--colors=line:none", "--colors=column:none", "--colors=match:none", "--colors=match:fg:1",
  "--max-columns=20000", "--max-columns-preview",
}

local function split_matches(text)
  text = text:gsub("\27%[0m\27%[38;5;1m", mark)
  local parts, position = {}, 1
  while true do
    local first, last = text:find(mark, position, true)
    if not first then
      break
    end
    local stop = text:find(reset, last + 1, true) or #text + 1
    table.insert(parts, { text = text:sub(position, first - 1) })
    table.insert(parts, { text = text:sub(last + 1, stop - 1), matched = true })
    position = stop + #reset
  end
  table.insert(parts, { text = text:sub(position) })
  return parts
end

function M.path(raw_line)
  local path = raw_line:match("^\27%[0m(%Z-)\27%[0m%z")
  return path and (path:gsub("^%./", ""))
end

function M.parse_line(raw_line)
  local number, column, text = raw_line:match(place_and_text)
  return { number = tonumber(number), column = tonumber(column), parts = split_matches(text) }
end

function M.reader()
  local unfinished_line, current, current_prefix, complete = "", nil, nil, {}
  local reader = {}

  local function start_file(raw_line)
    table.insert(complete, current)
    current, current_prefix = { path = M.path(raw_line), raw_lines = {} }, raw_line:match("^%Z+%z")
  end

  local function add(raw_line)
    if not raw_line:find("%z") then
      return
    elseif not current or not vim.startswith(raw_line, current_prefix) then
      start_file(raw_line)
    end
    table.insert(current.raw_lines, raw_line)
  end

  function reader.feed(data)
    data = unfinished_line .. data
    local rest_starts = 1
    for raw_line, after in data:gmatch("([^\n]*)\n()") do
      add(raw_line)
      rest_starts = after
    end
    unfinished_line = data:sub(rest_starts)
  end

  function reader.finish()
    table.insert(complete, current)
    current = nil
  end

  function reader.take()
    local files = complete
    complete = {}
    return files
  end

  return reader
end

return M
