local words = require("text")
local M = {}

M.fields = {
  { name = "text", title = "Text or hash", short_title = "Text", key = "t" },
  { name = "branch", title = "Branch", short_title = "Branch", key = "b" },
  { name = "user", title = "User", short_title = "User", key = "u" },
  { name = "date", title = "Date", short_title = "Date", key = "d" },
  { name = "path", title = "Path", short_title = "Path", key = "p" },
}

function M.value_of(name, value)
  if name == "branch" then
    return value.name
  end
  return name == "date" and value.label or value
end

function M.label_of(field, value)
  return field.short_title .. ": " .. words.shorten(words.clean(M.value_of(field.name, value)), 24)
end

function M.chips(filter)
  local chunks = {}
  for _, field in ipairs(M.fields) do
    local name, value = field.name, filter[field.name]
    if value then
      local label = " " .. M.label_of(field, value) .. " "
      chunks[#chunks + 1] = { label, "GitWindowFilterActive", { filter = name }, "GitWindowFilterActiveHover" }
      chunks[#chunks + 1] = { "× ", "GitWindowFilterClear", { clear = name }, "GitWindowFilterClearHover" }
    else
      chunks[#chunks + 1] = { " " .. field.title .. " ▾ ", "GitWindowFilter", { filter = name }, "GitWindowFilterHover" }
    end
    chunks[#chunks + 1] = { " ", "GitWindowBar" }
  end
  return chunks
end

function M.short_chips(filter)
  local count = vim.tbl_count(filter)
  if count == 0 then
    return { { " Filter ▾ ", "GitWindowFilter", { filter = "any" }, "GitWindowFilterHover" } }
  end
  return {
    { " Filter: " .. count .. " ▾ ", "GitWindowFilterActive", { filter = "any" }, "GitWindowFilterActiveHover" },
    { "× ", "GitWindowFilterClear", { clear = "all" }, "GitWindowFilterClearHover" },
  }
end

return M
