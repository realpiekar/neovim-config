local processes = require("pvim.health.processes")
local M = {}

local unreadable = "unreadable"

local function read_lock(root)
  local locked = vim.json.decode(vim.fn.readblob(root .. "/lazy-lock.json"))
  return vim.tbl_map(function(plugin)
    return plugin.commit
  end, locked)
end

local function questions(folder)
  local commands = {}
  for name, kind in vim.fs.dir(folder) do
    if kind == "directory" then
      commands[name] = { "git", "--git-dir", vim.fs.joinpath(folder, name, ".git"), "rev-parse", "HEAD" }
    end
  end
  return commands
end

local function names_where(plugins, matches)
  local names = vim.tbl_filter(matches, vim.tbl_keys(plugins))
  table.sort(names)
  return names
end

local function missing_advice(missing)
  if vim.list_contains(missing, "lazy.nvim") then
    return "Restart Neovim with git and the network available: plugins are installed at the start"
  end
  return "Run `:Lazy install`"
end

function M.judge(locked, installed)
  local missing = names_where(locked, function(name)
    return not installed[name]
  end)
  local moved = names_where(locked, function(name)
    return installed[name] and installed[name] ~= locked[name] and installed[name] ~= unreadable
  end)
  local unknown = names_where(locked, function(name)
    return installed[name] == unreadable
  end)
  local unused = names_where(installed, function(name)
    return not locked[name]
  end)
  local findings = {}
  local function add(names, level, text, advice)
    if #names > 0 then
      table.insert(findings, { level = level, text = text:format(table.concat(names, ", ")), advice = advice })
    end
  end
  add(missing, "error", "Missing plugins: %s\nDoes not work: their windows, keys and colours", missing_advice(missing))
  add(moved, "warn", "Not at the commit from lazy-lock.json: %s\nMay not work: anything these plugins do", "Run `:Lazy restore`")
  add(unknown, "info", "The installed commit cannot be read, git does not answer: %s")
  add(unused, "warn", "No longer used, only taking space: %s", "Run `:Lazy clean`")
  if #missing + #moved + #unknown == 0 then
    local count = vim.tbl_count(locked)
    table.insert(findings, 1, { level = "ok", text = count .. " plugins at the commits from lazy-lock.json" })
  end
  return findings
end

function M.start(root, folder)
  local answers = processes.start_all(questions(folder))
  return function()
    return M.judge(read_lock(root), vim.tbl_map(function(answer)
      return answer.output or unreadable
    end, answers()))
  end
end

return M
