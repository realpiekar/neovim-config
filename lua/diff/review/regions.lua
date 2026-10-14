local M = {}
local escapes = { a = "\a", b = "\b", t = "\t", n = "\n", v = "\v", f = "\f", r = "\r" }

local function unquote(name)
  local quoted = name:match('^"(.*)"$')
  return quoted and quoted:gsub("\\(.)(%d?%d?)", function(first, rest)
    if first:find("%d") then
      return string.char(tonumber(first .. rest, 8))
    end
    return (escapes[first] or first) .. rest
  end) or name
end

local function path_in(line, prefix)
  local name = line:match("^... (.-)\t?$")
  return unquote(name):match("^" .. prefix .. "/(.*)$")
end

local function read_lines(lines, index, region, old_left, new_left)
  while old_left + new_left > 0 and index < #lines do
    index = index + 1
    local kind, text = lines[index]:sub(1, 1), lines[index]:sub(2)
    if kind == "-" or kind == " " then
      region.old[#region.old + 1] = text
      old_left = old_left - 1
    end
    if kind == "+" or kind == " " then
      region.new[#region.new + 1] = text
      new_left = new_left - 1
    end
  end
  return index
end

function M.parse(diff)
  local lines, regions = vim.split(diff, "\n", { plain = true }), {}
  local old_path, new_path
  local index = 1
  while index <= #lines do
    local line = lines[index]
    local old_start, old_count, new_start, new_count = line:match("^@@ %-(%d+),?(%d*) %+(%d+),?(%d*) @@")
    if old_start then
      local region = {
        old = {}, new = {}, old_path = old_path, new_path = new_path,
        old_start = tonumber(old_start), new_start = tonumber(new_start),
      }
      index = read_lines(lines, index, region, tonumber(old_count) or 1, tonumber(new_count) or 1)
      regions[#regions + 1] = region
    elseif vim.startswith(line, "diff --git ") then
      old_path, new_path = nil, nil
    elseif vim.startswith(line, "--- ") then
      old_path = path_in(line, "a")
    elseif vim.startswith(line, "+++ ") then
      new_path = path_in(line, "b")
    end
    index = index + 1
  end
  return regions
end

return M
