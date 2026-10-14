local filters = require("ui.search.text.filter")

local M = {}

M.line_break = "↵"

local function write_rules(rules, folder)
  local path = ("%s/rules-%s"):format(folder, vim.fn.sha256(table.concat(rules, "\n")))
  vim.fn.writefile(rules, path)
  return path
end

local function relative(options, files)
  return vim.tbl_map(function(file)
    return options.cwd and vim.fs.relpath(options.cwd, file) or file
  end, files)
end

function M.split(text)
  local query = text:match("^(.*%S)%s+%-%-%s*$")
  if query then
    return query, ""
  end
  local before, filter = text:match("^(.*%S)%s+%-%-%s+(.-)%s*$")
  return before or text, filter or ""
end

function M.protect(query)
  return M.split(query) == query and query or query .. " -- "
end

local function pattern_arguments(options)
  local query = options.query:gsub(M.line_break, "\n")
  local arguments = { options.case and "--case-sensitive" or "--smart-case" }
  if options.word then
    table.insert(arguments, "--word-regexp")
  end
  if not options.regex then
    table.insert(arguments, "--fixed-strings")
  end
  if query:find("\n", 1, true) or options.regex and query:find("\\n", 1, true) then
    table.insert(arguments, "--multiline")
  end
  return vim.list_extend(arguments, { "--regexp", query })
end

function M.searched_paths(options)
  local scope = options.scope or {}
  if scope.files then
    return vim.tbl_filter(filters.matcher(options.filter), relative(options, scope.files))
  elseif scope.folder then
    return relative(options, { scope.folder })
  end
  return { "./" }
end

function M.accepts(options)
  local matches_filter, only = filters.matcher(options.filter), nil
  if options.scope and options.scope.only then
    only = {}
    for _, path in ipairs(relative(options, options.scope.only)) do
      only[path] = true
    end
  end
  return function(path)
    return matches_filter(path) and (not only or only[path] == true)
  end
end

local function place_arguments(options)
  local scope, arguments = options.scope or {}, {}
  local only = scope.only and vim.tbl_filter(filters.matcher(options.filter), relative(options, scope.only))
  local rules = scope.files and {} or filters.rules(options.filter, only)
  if #rules > 0 then
    local folder = options.rules_folder or vim.fs.dirname(vim.fn.tempname())
    table.insert(arguments, "--ignore-file=" .. write_rules(rules, folder))
  end
  if scope.ignored then
    table.insert(arguments, "--no-ignore-vcs")
  end
  local paths = M.searched_paths(options)
  if #paths > 0 and (not only or #only > 0) then
    return vim.list_extend(arguments, vim.list_extend({ "--" }, paths))
  end
end

local function with_places(arguments, options)
  local places = place_arguments(options)
  return places and vim.iter({ "--no-config", "--hidden", "--glob=!.git", arguments, places }):flatten():totable()
end

function M.arguments(options)
  return with_places(vim.list_extend({ "--engine=auto" }, pattern_arguments(options)), options)
end

function M.listing_arguments(options)
  return with_places({ "--files", "--null" }, options)
end

return M
