local words = require("text")
local M = {}

local icon = "\u{e725}"
local longest_label, shortest_label, shortest_name = 40, 18, 8
local share_of_line = 1 / 4
local operation_titles = {
  rebase = "Rebasing", merge = "Merging", ["cherry-pick"] = "Cherry-picking", revert = "Reverting",
  am = "Applying patches", bisect = "Bisecting",
}

local function fit(name, operation, room)
  if not operation then
    return words.shorten(name, room)
  end
  local ending = " · " .. operation
  local room_for_name = room - words.width(ending)
  return room_for_name < shortest_name and words.fit(operation, room) or words.shorten(name, room_for_name) .. ending
end

function M.text(head, columns)
  local name = head.branch or head.hash and head.hash:sub(1, 8)
  if not name then
    return
  end
  local room = math.min(longest_label, math.floor(columns * share_of_line))
  return room < shortest_label and icon or icon .. " " .. fit(name, operation_titles[head.operation], room)
end

return M
