local M = {}

local extensions = {}
for extension in ([[
  astro bash bat c cc cjs cpp cs css csv dart ex exs fish go gql graphql groovy h hcl hpp hs html ini java js json jsx
  kt kts less lua md mdx mjs php pl ps1 py rb rs sass scala scss sh sql svelte svg swift tf toml ts tsx txt vim vue
  xml yaml yml zsh
]]):gmatch("%S+") do
  extensions[extension] = true
end

local function words(filter)
  local guarded = filter:gsub("%b{}", function(choices)
    return (choices:gsub(",", "\1"))
  end)
  return vim.iter(guarded:gmatch("[^,%s]+")):map(function(word)
    return (word:gsub("\1", ","))
  end):totable()
end

local function globs(word)
  word = word:gsub("^%.?/+", "")
  local folder = word:match("^(.-)/+$")
  if folder then
    return { "**/" .. folder .. "/**" }
  elseif word:find("[*?%[{]") then
    return { "**/" .. word, "**/" .. word .. "/**" }
  elseif word:find("/", 1, true) then
    return { "**/" .. word, "**/" .. word .. ".*", "**/" .. word .. "/**" }
  elseif extensions[word:lower()] or vim.startswith(word, ".") then
    return { "**/*." .. word:gsub("^%.", "") }
  end
  return { "**/*" .. word .. "*", "**/*" .. word .. "*/**" }
end

local function parse(filter)
  local include, exclude = {}, {}
  for _, word in ipairs(words(filter or "")) do
    local rejected = word:match("^!(.*)$")
    if (rejected or word):find("[^/!]") then
      vim.list_extend(rejected and exclude or include, globs(rejected or word))
    end
  end
  return include, exclude
end

local function any_case(glob)
  if glob:find("[", 1, true) then
    return glob
  end
  return (glob:gsub("%a", function(letter)
    return "[" .. letter:lower() .. letter:upper() .. "]"
  end))
end

local function literal(path)
  return (path:gsub("[\\*?%[%]{}!# ]", "\\%0"))
end

local function only_these(files)
  local rules, seen = { "*" }, {}
  for _, file in ipairs(files) do
    local folder = ""
    for name in vim.fs.dirname(file):gmatch("[^/]+") do
      folder = folder .. "/" .. literal(name)
      if name ~= "." and not seen[folder] then
        seen[folder] = true
        table.insert(rules, "!" .. folder .. "/")
      end
    end
    table.insert(rules, "!/" .. literal(file))
  end
  return rules
end

function M.rules(filter, files)
  local include, exclude = parse(filter)
  local rules = {}
  if files then
    rules = only_these(files)
  elseif #include > 0 then
    rules = { "*", "!*/" }
    for _, glob in ipairs(include) do
      table.insert(rules, "!" .. any_case(glob))
    end
  end
  for _, glob in ipairs(exclude) do
    table.insert(rules, any_case(glob))
  end
  return rules
end

function M.matcher(filter)
  local include, exclude = parse(filter)
  local function any(patterns)
    patterns = vim.tbl_map(function(glob)
      return vim.glob.to_lpeg(glob:lower())
    end, patterns)
    return function(path)
      return vim.iter(patterns):any(function(pattern)
        return pattern:match(path) ~= nil
      end)
    end
  end
  local included, excluded = any(include), any(exclude)
  return function(path)
    path = path:lower()
    return (#include == 0 or included(path)) and not excluded(path)
  end
end

function M.describe(filter)
  return table.concat(vim.tbl_map(function(word)
    return (word:gsub("^!", "not "))
  end, words(filter)), ", ")
end

return M
