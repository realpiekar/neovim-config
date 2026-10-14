local lines = require("ui.search.text.worker.lines")

local M = {}

local terminator = "\0"

function M.new(request, style)
  local printer = { matches = 0, files = 0, more = false }

  local function print_file(file)
    local unsaved = request.unsaved[file.path]
    if unsaved then
      file.path, file.entry_prefix = unsaved.name, unsaved.entry_prefix
    end
    file.more = request.most_lines_in_file ~= nil and #file.raw_lines >= request.most_lines_in_file
    printer.matches, printer.files = printer.matches + #file.raw_lines, printer.files + 1
    printer.more = printer.more or file.more
    io.stdout:write(table.concat(lines.format(file, style), terminator), terminator)
  end

  function printer.print(files)
    for _, file in ipairs(files) do
      if printer.matches >= request.most_lines then
        printer.more = true
        break
      end
      print_file(file)
    end
    io.stdout:flush()
  end

  return printer
end

return M
