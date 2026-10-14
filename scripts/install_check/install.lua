local config = vim.fn.stdpath("config")
local parsers_wait_ms = 150000

local function installed_commit(plugin)
  local result = vim.system({ "git", "-C", plugin.dir, "rev-parse", "HEAD" }, { text = true }):wait()
  return result.code == 0 and vim.trim(result.stdout) or "no commit"
end

local function plugin_problems(add)
  local locked = vim.json.decode(table.concat(vim.fn.readfile(vim.env.LOCK_FILE), "\n"))
  for name, plugin in vim.spairs(require("lazy.core.config").plugins) do
    for _, task in ipairs(plugin._.tasks or {}) do
      if task:has_errors() then
        add(("%s, %s: %s"):format(name, task.name, task:output(vim.log.levels.ERROR)))
      end
    end
    local commit = plugin._.installed and installed_commit(plugin) or "not installed"
    if not locked[name] then
      add(name .. " is not in lazy-lock.json")
    elseif commit ~= locked[name].commit then
      add(("%s: lazy-lock.json has %s, installed is %s"):format(name, locked[name].commit, commit))
    end
  end
end

local function lock_problems(add)
  local before, after = vim.fn.readblob(vim.env.LOCK_FILE), vim.fn.readblob(config .. "/lazy-lock.json")
  if before ~= after then
    add("the installation changed lazy-lock.json:\n" .. vim.trim(vim.text.diff(before, after, { ctxlen = 0 })))
  end
end

local function query_files(language)
  local files = {}
  for _, path in ipairs(vim.api.nvim_get_runtime_file("queries/" .. language .. "/*.scm", true)) do
    local query = vim.fn.fnamemodify(path, ":t:r")
    for _, file in ipairs(vim.treesitter.query.get_files(language, query)) do
      files[file] = true
    end
  end
  return files
end

local function query_problems(language, add)
  for path in vim.spairs(query_files(language)) do
    local source = table.concat(vim.fn.readfile(path), "\n")
    local ok, problem = pcall(vim.treesitter.query.parse, language, source)
    if not ok then
      add(("%s does not fit the %s parser: %s"):format(vim.fs.relpath(config, path) or path, language, problem))
    end
  end
end

local function parser_problems(add)
  local wanted = require("plugins.treesitter").opts.languages
  require("nvim-treesitter").install(wanted):wait(parsers_wait_ms)
  for _, language in ipairs(wanted) do
    if vim.uv.fs_stat(vim.fn.stdpath("data") .. "/site/parser/" .. language .. ".so") then
      query_problems(language, add)
    else
      add("the parser for " .. language .. " is not installed")
    end
  end
  query_problems("lua", add)
end

local problems = {}
local function add(problem)
  table.insert(problems, problem)
end

for _, check in ipairs({ plugin_problems, lock_problems, parser_problems }) do
  local ok, problem = pcall(check, add)
  if not ok then
    add(problem)
  end
end
vim.wait(200)
if vim.uv.fs_stat(vim.env.ERRORS_FILE) then
  table.insert(problems, 1, table.concat(vim.fn.readfile(vim.env.ERRORS_FILE), "\n"))
end
io.stderr:write("\n", table.concat(problems, "\n"), "\n")
vim.cmd(#problems == 0 and "qall!" or "cquit!")
