local process = require("replace.search.process")
local query = require("ui.search.text.query")

local M = { program = "ast-grep" }

local longest_arguments_bytes = 200000

local function variables(text)
  local names = {}
  for name in text:gmatch("%$+([%u_][%u%d_]*)") do
    names[name] = true
  end
  return names
end

function M.problem_in(pattern, replacement)
  local known = variables(pattern)
  for name in vim.spairs(variables(replacement)) do
    if not known[name] then
      return ("$%s is not in the pattern"):format(name)
    end
  end
end

local function searched_files(options)
  if options.scope.files then
    return query.searched_paths(options)
  end
  local arguments = query.listing_arguments(options)
  if not arguments then
    return {}
  end
  local result, problem = process.run(vim.list_extend({ "rg" }, arguments), options.cwd)
  return result and vim.split(result.output, "\0", { trimempty = true }), problem
end

local function batches(files)
  local all, current, bytes = {}, {}, 0
  for _, file in ipairs(files) do
    if bytes + #file > longest_arguments_bytes then
      table.insert(all, current)
      current, bytes = {}, 0
    end
    table.insert(current, file)
    bytes = bytes + #file + 1
  end
  return #current > 0 and vim.list_extend(all, { current }) or all
end

local function add_match(found, match, takes_variables)
  if takes_variables and not match.metaVariables then
    return
  end
  local path = match.file:gsub("^%./", "")
  found[path] = found[path] or {}
  table.insert(found[path], {
    start = match.range.byteOffset.start, finish = match.range.byteOffset["end"], found = match.text,
    replacement = match.replacement,
  })
end

function M.search(options, replacement)
  local files, problem = searched_files(options)
  local found, takes_variables = {}, next(variables(options.query)) ~= nil
  local command = { M.program, "run", "--pattern", options.query, "--rewrite", replacement, "--json=stream", "--" }
  for _, batch in ipairs(batches(files or {})) do
    local result
    result, problem = process.run(vim.list_extend(vim.list_slice(command), batch), options.cwd)
    if not result or result.output == "" and result.errors ~= "" then
      return nil, problem or result.errors:match("^[^\n]+")
    end
    process.each_line(result.output, function(match)
      add_match(found, match, takes_variables)
    end)
  end
  return files and found, problem
end

return M
