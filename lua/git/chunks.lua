local words = require("text")
local M = {}

function M.text(chunks)
  local parts = {}
  for index, chunk in ipairs(chunks) do
    parts[index] = chunk[1]
  end
  return table.concat(parts)
end

function M.counts(added, removed)
  local chunks = {}
  if (added or 0) > 0 then
    chunks[1] = { "+" .. added, "ChangeAdd" }
  end
  if (removed or 0) > 0 then
    chunks[#chunks + 1] = { (#chunks > 0 and " -" or "-") .. removed, "ChangeDelete" }
  end
  return chunks
end

function M.width(chunks)
  local width = 0
  for _, chunk in ipairs(chunks) do
    width = width + words.width(chunk[1])
  end
  return width
end

return M
