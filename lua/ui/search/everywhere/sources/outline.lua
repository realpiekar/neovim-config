local lists = require("ui.search.everywhere.ranking.list")
local outline = require("symbols.outline")
local queries = require("ui.search.everywhere.ranking.query")
local rank = require("ui.search.everywhere.ranking.rank")
local rows = require("ui.search.everywhere.rows")
local M = {}

local indent = "  "

function M.new(options)
  local source = { prefix = "@", label = "Symbols" }
  local buf, definitions, list = options.present_buf, nil, nil

  local function read()
    definitions, list = outline.read(buf), lists.new()
    for _, definition in ipairs(definitions) do
      lists.add(list, definition.name, true)
    end
  end

  local function row(index, query, palette)
    local definition = definitions[index]
    local is_filtered = #query.terms > 0
    local parts = {
      rows.highlight(definition.name, rank.marks(query, list, index), 0, "", palette),
      rows.paint(definition.kind, palette.muted),
    }
    if is_filtered and definition.container ~= "" then
      table.insert(parts, rows.paint(definition.container, palette.muted))
    end
    local entry = rows.buffer_entry(buf, vim.api.nvim_buf_get_name(buf), definition.row + 1, definition.column + 1)
    return entry .. "\t" .. (is_filtered and "" or indent:rep(definition.depth)) .. table.concat(parts, "  ")
  end

  function source.rows(text, palette)
    if not definitions then
      read()
    end
    local query = queries.parse(text)
    return vim.tbl_map(function(index)
      return row(index, query, palette)
    end, rank.filter(list, query))
  end

  return source
end

return M
