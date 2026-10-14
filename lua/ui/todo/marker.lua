local M = {}

M.kinds = { "REVIEW", "FIXME", "TODO" }

local opener_or_quote = "[\"'`</*#;%%-]"
local prose = { asciidoc = true, help = true, markdown = true, mdx = true, org = true, rst = true, text = true }

local block_openers = {
  { text = "<!--", after = ".", closer = "-->" },
  { text = "/*", after = "[%s;,=(){}%[%]]", closer = "*/" },
}
local openers = vim.list_extend({
  { text = "//", after = "[%s;,(){}%[%]]" },
  { text = "--", after = "[%s;,){}%]]" },
  { text = "#", after = "[%s;,){}%]]" },
  { text = ";", after = "%s" },
  { text = "%", after = "%s" },
  { text = "* ", closer = "*/" },
}, block_openers)

function M.group(kind)
  return "Comment" .. kind:sub(1, 1) .. kind:sub(2):lower()
end

local function mentions_kind(line)
  for _, kind in ipairs(M.kinds) do
    if line:find(kind, 1, true) then
      return true
    end
  end
  return false
end

local function opener_at(line, position, allowed)
  local previous = line:sub(position - 1, position - 1)
  local leading = position == line:find("%S")
  for _, opener in ipairs(allowed) do
    if line:sub(position, position + #opener.text - 1) == opener.text
      and (leading or opener.after and previous:find(opener.after)) then
      return opener
    end
  end
end

local function skip_string(line, position)
  local quote = line:sub(position, position)
  if not quote:find("[\"'`]") or quote == "'" and line:sub(position - 1, position - 1):find("[%w&<]") then
    return position + 1
  end
  local _, closing = line:find("[^\\]" .. quote, position)
  return (closing or position) + 1
end

local function stands_alone(comment, first, after)
  return not comment:sub(first - 1, first - 1):find("[\"'`.$]")
    and not comment:find("^[\"'`]", after)
    and not comment:find("^[./=-][%a_]", after)
end

local function first_marker(comment, start)
  local found
  for _, kind in ipairs(M.kinds) do
    for first, after in comment:gmatch("()%f[%w_]" .. kind .. "()%f[^%w_]") do
      if first >= start and (not found or first < found.column) and stands_alone(comment, first, after) then
        found = { kind = kind, column = first, text = vim.trim(comment:sub(after):gsub("^[%s:%]]+", "")) }
      end
    end
  end
  return found
end

function M.find(line, filetype)
  if not mentions_kind(line) then
    return
  end
  local allowed = prose[filetype] and block_openers or openers
  local position = line:find(opener_or_quote)
  while position do
    local opener = opener_at(line, position, allowed)
    if opener then
      local start = position + #opener.text
      local closing = opener.closer and line:find(opener.closer, start, true)
      local comment_end = closing and closing - 1 or #line
      local found = first_marker(line:sub(1, comment_end), start)
      if found or not closing then
        return found
      end
      position = closing + #opener.closer
    else
      position = skip_string(line, position)
    end
    position = line:find(opener_or_quote, position)
  end
end

return M
