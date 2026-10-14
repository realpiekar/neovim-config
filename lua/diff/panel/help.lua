local popup = require("popup")
local readable_key = require("popup.keys").hint
local text = require("text")
local M = {}

local key_columns = 19

local file_keys = {
  { keys = "]f  [f", action = "Next and previous file, also after a count" },
  { keys = "]c  [c", action = "Next and previous change" },
  { keys = "q", action = "Close diff" },
}

local function key_line(keys, action)
  return text.pad(keys, key_columns) .. action
end

local function group_by_action(keys)
  local groups = {}
  for _, key in ipairs(keys) do
    local name, action, last = readable_key(key[1]), key[2], groups[#groups]
    if last and last.action == action then
      last.keys = last.keys .. " " .. name
    else
      table.insert(groups, { keys = name, action = action })
    end
  end
  return groups
end

function M.lines(keys)
  local lines = {}
  for _, group in ipairs(group_by_action(keys)) do
    table.insert(lines, key_line(group.keys, group.action))
  end
  vim.list_extend(lines, { "", "In the compared files:" })
  for _, group in ipairs(file_keys) do
    table.insert(lines, key_line(group.keys, group.action))
  end
  return lines
end

function M.show(keys)
  popup.dialog({ title = "Changed files", text = M.lines(keys), buttons = { { label = "Close" } } })
end

return M
