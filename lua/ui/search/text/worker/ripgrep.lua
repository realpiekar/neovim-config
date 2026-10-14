local output = require("ui.search.text.worker.output")
local query = require("ui.search.text.query")

local M = {}

function M.start(options, most_lines_in_file)
  local reader = output.reader()
  local accepts = query.accepts(options)
  local search = { finished = false, errors = "", stop = function() end }
  function search.take()
    return vim.tbl_filter(function(file)
      return accepts(file.path)
    end, reader.take())
  end
  local arguments = query.arguments(options)
  if not arguments then
    search.finished, search.has_no_files = true, true
    return search
  end
  local command = vim.list_extend({ "rg" }, output.flags)
  if most_lines_in_file then
    table.insert(command, "--max-count=" .. most_lines_in_file)
  end
  local process = vim.system(vim.list_extend(command, arguments), {
    cwd = options.cwd,
    stdout = function(_, data)
      if data then
        reader.feed(data)
      end
    end,
    stderr = function(_, data)
      search.errors = search.errors .. (data or "")
    end,
  }, function()
    reader.finish()
    search.finished = true
  end)
  search.stop = function()
    process:kill("sigkill")
  end
  return search
end

function M.wait(search, longest_ms)
  vim.wait(longest_ms, function()
    return search.finished
  end, 1)
end

return M
