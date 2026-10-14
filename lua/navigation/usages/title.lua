local rows = require("navigation.usages.rows")

local M = {}

local names = { read = "reads", import = "imports", text = "comments" }

local function counted(number, word)
  return ("%d %s%s"):format(number, word, number == 1 and "" or "s")
end

local function hidden_names(hidden)
  local found = {}
  for _, kind in ipairs(rows.kinds) do
    table.insert(found, hidden[kind] and names[kind] or nil)
  end
  return found
end

local function doubts(target, unsure)
  local parts = {}
  if target.is_out_of_reach then
    table.insert(parts, "defined elsewhere, not imported here")
  elseif not target.targets[1] then
    table.insert(parts, target.is_indexed and "definition not found" or "definition not indexed yet")
  elseif target.same_name > 1 then
    table.insert(parts, ("%d definitions share the name"):format(target.same_name))
  end
  table.insert(parts, unsure > 0 and ("%d uncertain ?"):format(unsure) or nil)
  return parts
end

function M.of(target, files, hidden, problem, progress)
  local count = rows.count(files)
  local parts = { ("Usages of %s: %d in %s"):format(target.label, count.total, counted(count.files, "file")) }
  table.insert(parts, problem)
  if progress then
    table.insert(parts, ("reading %d of %s"):format(progress.read, counted(progress.total, "file")))
  else
    vim.list_extend(parts, doubts(target, count.unsure))
  end
  local not_shown = hidden_names(hidden)
  if not_shown[1] then
    table.insert(parts, "hidden: " .. table.concat(not_shown, ", "))
  end
  return " " .. table.concat(parts, " | ") .. " "
end

return M
