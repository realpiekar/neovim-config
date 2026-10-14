local order = require("ui.search.text.worker.order")
local ripgrep = require("ui.search.text.worker.ripgrep")

local M = {}

local first_batch_ms, batch_after_recent_ms, next_batch_ms, longest_ms = 60, 400, 100, 600000

local function print_these(request, options, printer, files)
  local search = ripgrep.start(options, request.most_lines_in_file)
  ripgrep.wait(search, longest_ms)
  printer.print(order.sort_by_place(search.take(), files))
  return search
end

local function print_recent(request, options, printer)
  if #request.recent > 0 then
    local scope = vim.tbl_extend("force", options.scope, { only = request.recent })
    print_these(request, vim.tbl_extend("force", options, { scope = scope }), printer, request.recent)
  end
end

local function without(files, paths)
  return vim.tbl_filter(function(file)
    return not vim.tbl_contains(paths, file.path)
  end, files)
end

local function count_lines(files)
  return vim.iter(files):fold(0, function(count, file)
    return count + #file.raw_lines
  end)
end

local function print_project(request, options, printer)
  local search = ripgrep.start(options, request.most_lines_in_file)
  print_recent(request, options, printer)
  local wait_ms = printer.matches > 0 and batch_after_recent_ms or first_batch_ms
  local held_back, finished, enough = {}, nil, nil
  repeat
    ripgrep.wait(search, wait_ms)
    finished = search.finished
    local files = vim.list_extend(held_back, without(search.take(), request.recent))
    enough = printer.matches + count_lines(files) >= request.most_lines
    local source, other = order.source_and_other(order.sort(files))
    printer.print(source)
    held_back = other
    if finished or enough or printer.matches == 0 then
      printer.print(held_back)
      held_back = {}
    end
    wait_ms = next_batch_ms
  until finished or enough
  if not finished then
    search.stop()
    printer.more = true
  end
  return search
end

function M.print(request, options, printer)
  local files = options.scope.files or options.scope.only
  if files then
    return print_these(request, options, printer, files)
  end
  return print_project(request, options, printer)
end

return M
