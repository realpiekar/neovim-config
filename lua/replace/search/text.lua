local process = require("replace.search.process")
local query = require("ui.search.text.query")

local M = {}

local function bytes_of(value)
  return value.text or vim.base64.decode(value.bytes)
end

function M.uses_groups(options, replacement)
  return options.regex and replacement:find("$", 1, true) ~= nil
end

local function unescape(replacement)
  return (replacement:gsub("\\([nt\\])", { n = "\n", t = "\t", ["\\"] = "\\" }))
end

local function command_for(options, replacement)
  local arguments = query.arguments(options)
  if not arguments then
    return nil
  end
  local command = { "rg", "--json" }
  if M.uses_groups(options, replacement) then
    vim.list_extend(command, { "--replace", replacement })
  end
  return vim.list_extend(command, arguments)
end

local function edits_in(data, replacement, needs_groups)
  return vim.tbl_map(function(match)
    local start = data.absolute_offset + match.start
    return {
      start = start, finish = start + match["end"] - match.start, found = bytes_of(match.match),
      replacement = needs_groups and bytes_of(match.replacement) or replacement,
    }
  end, data.submatches)
end

local function problem_in(errors)
  local expression = errors:match("error: ([^\n]+)")
  return expression and "Not a valid regular expression: " .. expression or errors:match("^[^\n]+")
end

function M.search(options, replacement)
  replacement = options.regex and unescape(replacement) or replacement
  local command = command_for(options, replacement)
  if not command then
    return {}
  end
  local result, problem = process.run(command, options.cwd)
  if not result then
    return nil, problem
  elseif result.output == "" and result.errors ~= "" then
    return nil, problem_in(result.errors)
  end
  local found, needs_groups = {}, M.uses_groups(options, replacement)
  if needs_groups and result.output:find('"submatches"', 1, true) and not result.output:find('"replacement"', 1, true) then
    return nil, "Groups such as $1 need ripgrep 15 or newer"
  end
  process.each_line(result.output, function(event)
    if event.type == "match" then
      local path = bytes_of(event.data.path):gsub("^%./", "")
      found[path] = vim.list_extend(found[path] or {}, edits_in(event.data, replacement, needs_groups))
    end
  end)
  return found
end

return M
