local lua_folder = vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(arg[0]))) .. "/lua/"
package.path = lua_folder .. "?.lua;" .. lua_folder .. "?/init.lua;" .. package.path

local file_text = require("ui.search.file_text")
local icons = require("ui.search.text.worker.icons")
local printers = require("ui.search.text.worker.printer")
local requests = require("ui.search.text.request")
local results = require("ui.search.text.worker.results")
local status = require("ui.search.text.worker.status")

local function searched_text(request, typed)
  if request.filtering then
    return file_text.read(request.live_query)
  end
  file_text.write(request.live_query, typed)
  return typed
end

local function search(request, options)
  if options.query == "" and not request.lists_all_lines then
    return status.empty_query()
  end
  local printer = printers.new(request, {
    layout = request.layout, columns = request.columns, colors = request.colors, icon = icons.painter(request.icons),
  })
  local finished_search = results.print(request, options, printer)
  if printer.matches == 0 then
    return status.nothing_found(finished_search)
  end
  return status.found(printer, options.query == "")
end

local request = vim.json.decode(file_text.read(arg[1]))
local options = requests.options(request, searched_text(request, arg[2] or ""), vim.fs.dirname(arg[1]))
local message = search(request, options)
file_text.write(request.status, status.paint(message, options.filter, request.colors))
