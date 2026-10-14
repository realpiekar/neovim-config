local time_slices = require("time_slices")

local M = {}

M.most_changes = 50000
M.too_many = "Too many matches, search for a longer text or in fewer files"

local function count_lines(data)
  return select(2, data:gsub("\n", ""))
end

function M.run(command, folder)
  local parts, lines, result = {}, 0, nil
  local process
  local function collect(_, data)
    if data then
      table.insert(parts, data)
      lines = lines + count_lines(data)
      if lines > 2 * M.most_changes then
        process:kill("sigkill")
      end
    end
  end
  local started, problem = pcall(function()
    process = vim.system(command, { cwd = folder, stdout = collect }, function(finished)
      result = finished
    end)
  end)
  if not started then
    return nil, ("%s does not start: %s"):format(command[1], problem:match("E%u+: .*") or problem)
  end
  time_slices.wait_until(function()
    return result ~= nil
  end)
  if lines > 2 * M.most_changes then
    return nil, M.too_many
  end
  return { output = table.concat(parts), errors = vim.trim(result.stderr or "") }
end

function M.each_line(output, visit)
  for line in output:gmatch("[^\n]+") do
    visit(vim.json.decode(line))
    time_slices.pause()
  end
end

return M
