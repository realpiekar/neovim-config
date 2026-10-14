local lists = require("ui.search.everywhere.ranking.list")
local M = {}

local most_files, progress_interval_ms = 300000, 250
local last = {}

local function new_list()
  return vim.tbl_extend("error", lists.new(), { listed = 0 })
end

local function reader(list, on_full)
  local rest = ""
  return function(_, data)
    if not data or list.count >= most_files then
      return
    end
    data = rest .. data
    local last = 0
    for path, stop in data:gmatch("([^\n]+)\n()") do
      path = path:gsub("^%./", "")
      list.listed = list.listed + 1
      if not list.place[path] then
        lists.add(list, path)
      end
      last = stop - 1
    end
    rest = data:sub(last + 1)
    if list.count >= most_files then
      on_full()
    end
  end
end

local function same_files(old, new)
  if old.listed ~= new.listed then
    return false
  end
  for index = 1, new.count do
    if not old.place[new.text[index]] then
      return false
    end
  end
  return true
end

local function stop_timer(listing)
  if listing.timer then
    listing.timer:stop()
    listing.timer:close()
    listing.timer = nil
  end
end

local function finish(listing, list, complete)
  listing.process = nil
  stop_timer(listing)
  local changed = listing.list == list or not same_files(listing.list, list)
  listing.list, listing.complete = list, complete
  if changed then
    listing.on_change()
  end
end

local function report_progress(listing, list)
  local reported = 0
  listing.timer = vim.uv.new_timer()
  listing.timer:start(progress_interval_ms, progress_interval_ms, vim.schedule_wrap(function()
    if listing.timer and list.count > reported then
      reported = list.count
      listing.on_change()
    end
  end))
end

local function start(listing, cwd, command)
  local list = new_list()
  if not listing.complete then
    listing.list = list
    report_progress(listing, list)
  end
  local process
  process = vim.system({ "sh", "-c", "exec " .. command }, {
    cwd = cwd, stderr = false,
    stdout = reader(list, function()
      process:kill("sigterm")
    end),
  }, vim.schedule_wrap(function()
    if listing.process == process then
      finish(listing, list, true)
    end
  end))
  listing.process = process
end

function M.open(cwd, command, on_change)
  if last.cwd ~= cwd or last.command ~= command then
    last = { cwd = cwd, command = command, listing = { list = new_list(), complete = false } }
  end
  local listing = last.listing
  listing.on_change = on_change
  if not listing.process then
    start(listing, cwd, command)
  end
  return listing
end

function M.close(listing)
  listing.on_change = function() end
  if listing.process and not listing.complete then
    listing.process:kill("sigterm")
    listing.process = nil
    stop_timer(listing)
  end
end

return M
