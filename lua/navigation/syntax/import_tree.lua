local M = {}

local everything = { ["*"] = true, ["_"] = true, given = true }

local function split_at_commas(text)
  local parts, depth, start = {}, 0, 1
  for position, mark in text:gmatch("()([{},])") do
    if mark == "," and depth == 0 then
      table.insert(parts, text:sub(start, position - 1))
      start = position + 1
    elseif mark ~= "," then
      depth = depth + (mark == "{" and 1 or -1)
    end
  end
  table.insert(parts, text:sub(start))
  return parts
end

local function join(prefix, path)
  return prefix == "" and path or path == "" and prefix or prefix .. "." .. path
end

local function add_name(found, prefix, text)
  local path, alias = text:match("^(.-)%s+as%s+(%S+)$")
  if not path then
    path, alias = text:match("^(.-)%s*=>%s*(%S+)$")
  end
  local whole = join(prefix, path or text)
  if whole:match("[^.]+$") == "self" then
    whole = whole:gsub("%.self$", "")
  end
  local module, name = whole:match("^(.*)%.([^.]+)$")
  if everything[name or whole] then
    table.insert(found, { module = module or "", wildcard = true })
  elseif alias ~= "_" then
    table.insert(found, { module = module or "", name = name or whole, alias = alias })
  end
end

local function add_tree(found, prefix, text)
  text = vim.trim(text)
  local path, group = text:match("^(.-)%.?%s*{(.*)}$")
  if group then
    for _, part in ipairs(split_at_commas(group)) do
      add_tree(found, join(prefix, path), part)
    end
  elseif text ~= "" then
    add_name(found, prefix, text)
  end
end

function M.expand(text)
  local found = {}
  local plain = text:gsub("//[^\n]*", ""):gsub("^import%s+", ""):gsub("^_root_%.", ""):gsub("%s*::%s*", ".")
  for _, part in ipairs(split_at_commas(plain)) do
    add_tree(found, "", part)
  end
  return found
end

return M
