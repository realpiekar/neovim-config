local lists = require("ui.search.everywhere.ranking.list")
local queries = require("ui.search.everywhere.ranking.query")
local rank = require("ui.search.everywhere.ranking.rank")
local recent = require("ui.search.recent")
local rows = require("ui.search.everywhere.rows")
local M = {}

function M.new(options)
  local source = { prefix = "", label = "Recent files" }
  local everywhere, list, paths = false, nil, nil

  local function read()
    list = lists.new()
    paths = recent.paths(not everywhere and options.cwd or nil, options.previous_buf, options.present)
    for _, path in ipairs(paths) do
      lists.add(list, rows.shown_path(path, options.cwd))
    end
  end

  source.open = read

  function source.rows(text, palette)
    local query = queries.parse(text, options.cwd)
    return vim.tbl_map(function(index)
      return rows.file({ path = list.text[index], entry = paths[index], marks = rank.marks(query, list, index) }, palette)
    end, rank.filter(list, query))
  end

  source.actions = {
    ["ctrl-x"] = {
      desc = "toggle-all-projects",
      run = function()
        everywhere = not everywhere
        read()
      end,
    },
  }

  function source.hints()
    return { { key = "^X", label = "All projects", on = everywhere } }
  end

  return source
end

return M
