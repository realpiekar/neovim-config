local listing = require("ui.search.everywhere.listing")
local lists = require("ui.search.everywhere.ranking.list")
local queries = require("ui.search.everywhere.ranking.query")
local rank = require("ui.search.everywhere.ranking.rank")
local recent = require("ui.search.recent")
local rows = require("ui.search.everywhere.rows")
local usage = require("ui.search.recent.usage")
local M = {}

local present_file_points = -30

local function inside(root, paths)
  return vim.tbl_map(function(path)
    return path:sub(#root + 2)
  end, paths)
end

local function add_missing(list, paths)
  for _, path in ipairs(paths) do
    if not list.place[path] then
      lists.add(list, path)
    end
  end
end

local function recent_first(list, recent_paths, results)
  local ordered, seen = {}, {}
  for _, path in ipairs(recent_paths) do
    local index = list.place[path]
    if index then
      ordered[#ordered + 1], seen[index] = index, true
    end
  end
  for _, index in ipairs(results) do
    if not seen[index] then
      ordered[#ordered + 1] = index
    end
  end
  return ordered
end

local function place_suffix(query)
  return query.line and (":%d:%d:"):format(query.line, query.column or 1) or ""
end

local function add_toggles(source, flags, list_again)
  local function switch(name)
    return function()
      flags[name] = not flags[name]
      list_again()
    end
  end

  source.actions = {
    f7 = { run = switch("hidden"), desc = "toggle-hidden-files" },
    f8 = { run = switch("no_ignore"), desc = "toggle-ignored-files" },
  }

  function source.hints()
    local hints = { { key = "F8", label = "Ignored files", on = flags.no_ignore } }
    if not flags.hidden then
      table.insert(hints, { key = "F7", label = "Without hidden files", on = true })
    end
    return hints
  end
end

function M.new(options)
  local source = { prefix = "", label = "Files" }
  local flags = { hidden = true, no_ignore = false }
  local files, recent_paths, bonuses, notify

  local function start()
    files = listing.open(options.cwd, options.command(flags), function()
      notify()
    end)
  end

  function source.open(on_change)
    notify = on_change
    recent_paths = inside(options.cwd, recent.paths(options.cwd, options.previous_buf, options.present))
    bonuses = usage.bonuses(options.cwd, os.time())
    bonuses[options.present:sub(#options.cwd + 2)] = present_file_points
    start()
  end

  function source.close()
    listing.close(files)
  end

  function source.rows(text, palette)
    local query, list = queries.parse(text, options.cwd), files.list
    if not options.has_fixed_files then
      add_missing(list, recent_paths)
    end
    local results = rank.search(list, query, bonuses)
    if #query.terms == 0 then
      results = recent_first(list, recent_paths, results)
    end
    return vim.tbl_map(function(index)
      local path = list.text[index]
      return rows.file({ path = path, entry = path .. place_suffix(query), marks = rank.marks(query, list, index) }, palette)
    end, results)
  end

  if not options.has_fixed_files then
    add_toggles(source, flags, function()
      listing.close(files)
      start()
    end)
  end
  return source
end

return M
