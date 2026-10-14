local commands = require("ui.search.everywhere.commands")
local lists = require("ui.search.everywhere.ranking.list")
local queries = require("ui.search.everywhere.ranking.query")
local rank = require("ui.search.everywhere.ranking.rank")
local rows = require("ui.search.everywhere.rows")
local M = {}

function M.new(options)
  local source = { prefix = ">", label = "Commands" }
  local found, list

  local function read()
    found, list = commands.read(options.present_buf), lists.new()
    for _, command in ipairs(found) do
      lists.add(list, command.title, true)
    end
  end

  function source.rows(text, palette)
    if not found then
      read()
    end
    local query = queries.parse(text)
    return vim.tbl_map(function(index)
      local title = rows.highlight(found[index].title, rank.marks(query, list, index), 0, "", palette)
      return index .. "\t" .. title .. "  " .. rows.paint(found[index].keys, palette.key)
    end, rank.filter(list, query))
  end

  local function command_of(row)
    return row and found[tonumber(rows.entry(row))]
  end

  function source.run(selected)
    local command = command_of(selected[1])
    if command then
      vim.schedule(command.run)
    end
  end

  function source.preview(row)
    local command = command_of(row)
    return command and { content = vim.split(("%s\n\n%s\n\n%s"):format(command.title, command.keys, command.definition or ""), "\n") }
  end

  return source
end

return M
