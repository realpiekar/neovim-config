local marker = require("ui.todo.marker")
local time_slices = require("time_slices")

local M = {}

M.pattern = "\\b(" .. table.concat(marker.kinds, "|") .. ")\\b"

local command = {
  "rg", "--null", "--line-number", "--with-filename", "--no-heading", "--no-messages", "--color=never",
  "--max-columns=4096", "--hidden", "--glob=!.git", "--regexp", M.pattern, ".",
}

local function collect_rows(output, format)
  local rows = vim.defaulttable()
  local current_path, filetype
  for path, number, line in output:gmatch("%./([^%z\n]+)%z(%d+):([^\n]*)") do
    if path ~= current_path then
      current_path, filetype = path, vim.filetype.match({ filename = path }) or ""
    end
    local found = marker.find(line, filetype)
    if found then
      found.path, found.line = path, tonumber(number)
      table.insert(rows[found.kind][path], format(found))
    end
    time_slices.pause()
  end
  return rows
end

local function in_order(rows)
  local ordered = {}
  for _, kind in ipairs(marker.kinds) do
    for _, rows_of_file in vim.spairs(rows[kind]) do
      vim.list_extend(ordered, rows_of_file)
    end
  end
  return ordered
end

local function problem_in(result)
  if result.signal ~= 0 then
    return "ripgrep stopped with signal " .. result.signal
  elseif result.stdout == "" and result.stderr ~= "" then
    return vim.trim(result.stderr)
  end
end

function M.start(directory, format, done)
  local stopped, building = false, nil
  local function finish(result)
    if stopped then
      return
    end
    local problem = problem_in(result)
    if problem then
      done({}, "The search for comments failed: " .. problem)
      return
    end
    building = time_slices.run(function()
      return in_order(collect_rows(result.stdout, format))
    end, done)
  end
  local started, process = pcall(vim.system, command, { cwd = directory }, vim.schedule_wrap(finish))
  if not started then
    vim.schedule(function()
      finish({ signal = 0, stdout = "", stderr = process:match("E%u+: .*") or process })
    end)
  end
  return function()
    stopped = true
    if building then
      building.stop()
    end
    if started and not process:is_closing() then
      process:kill("sigterm")
    end
  end
end

return M
