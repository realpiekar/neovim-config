local M = {}
local loose = "%s\"'`<>|,;"
local strict = loose .. "()%[%]{}"

local function around(text, col, before, after)
  local head, tail = text:sub(1, col):match(before .. "$"), text:sub(col + 1):match("^" .. after)
  return head and tail and head .. tail or ""
end

local function read_token(token)
  local links = {}
  local function add(name, line, col)
    if name and name ~= "" then
      links[#links + 1] = { name = name, path = vim.fs.normalize(name), line = tonumber(line), col = tonumber(col) }
    end
  end
  token = token:gsub("^%*+", ""):gsub("[.:*/]+$", "")
  add(token)
  local name, line, rest = token:match("^(.-):(%d+)(%S*)$")
  if name then
    add(name, line, rest:match("^:(%d+)"))
  else
    add(token:match("^(.-)#L(%d+)%S*$"))
  end
  return links
end

function M.links_at(text, col)
  local tokens = {}
  for _, quote in ipairs({ '"', "'", "`" }) do
    local inside = "([^" .. quote .. "]*)"
    tokens[#tokens + 1] = around(text, col, quote .. inside, inside .. quote)
  end
  local wide = around(text, col, "[^" .. loose .. "]+", "[^" .. loose .. "]*")
  tokens[#tokens + 1] = wide
  tokens[#tokens + 1] = wide:gsub("^[%(%[{]+", ""):gsub("[%)%]}.:]+$", "")
  tokens[#tokens + 1] = around(text, col, "[^" .. strict .. "]+", "[^" .. strict .. "]*")
  return vim.iter(tokens):map(read_token):flatten():totable()
end

local function before_unmatched_bracket(address)
  for _, pair in ipairs({ "()", "[]", "{}" }) do
    local masked = address:gsub("%b" .. pair, function(group)
      return ("x"):rep(#group)
    end)
    address = address:sub(1, (masked:find(pair:sub(2), 1, true) or 0) - 1)
  end
  return address
end

function M.address_at(text, col)
  for first in text:gmatch("()https?://") do
    local address = before_unmatched_bracket(text:match("^[^%s\"'`<>|]+", first))
    if col >= first and col < first + #address then
      return address:gsub("[.,:;!?]+$", ""):match("^https?://.+")
    end
  end
end

function M.is_separator(text, col)
  return text:find("^[" .. strict .. "]", col) ~= nil
end

function M.join_wrapped(rows, clicked, col, width)
  local function continues(index)
    return rows[index] and rows[index + 1] and vim.api.nvim_strwidth(rows[index]) >= width
  end
  local from, to, text = clicked, clicked, rows[clicked] or ""
  while continues(to) do
    to = to + 1
    text = text .. rows[to]
  end
  while continues(from - 1) do
    from = from - 1
    text = rows[from] .. text
    col = col + #rows[from]
  end
  return text, col
end

return M
