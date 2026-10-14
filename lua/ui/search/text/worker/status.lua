local filters = require("ui.search.text.filter")

local M = {}

local hint = "Type to search.  Only some files:  text -- *.js   text -- src/api   text -- !test"

local function counted(number, more, one, many)
  local digits = tostring(number):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
  if more then
    digits = digits .. "+"
  end
  return digits .. " " .. (digits == "1" and one or many)
end

function M.found(printed, lists_lines)
  if lists_lines then
    return counted(printed.matches, printed.more, "line", "lines")
  end
  local matches = counted(printed.matches, printed.more, "match", "matches")
  return matches .. " in " .. counted(printed.files, false, "file", "files")
end

function M.nothing_found(search)
  local problem = search.errors:match("error: ([^\n]+)")
  if search.has_no_files then
    return "No files to search"
  end
  return problem and "Not a valid regular expression: " .. problem or "No matches"
end

function M.empty_query()
  return hint
end

function M.paint(message, filter, colors)
  local shown = colors.muted .. message .. colors.reset
  if filter ~= "" then
    shown = ("%s   %sFiles %s%s %s %s"):format(
      shown, colors.muted, colors.reset, colors.on, filters.describe(filter), colors.reset
    )
  end
  return shown
end

return M
