local M = {}
local api = vim.api
local cache = {}

local function treesitter(highlighter, buf, row, line)
  local items = {}
  highlighter.tree:for_each_tree(function(tree, parser)
    local lang = parser:lang()
    local query = highlighter:get_query(lang):query()
    if not query then
      return
    end
    for id, node, metadata in query:iter_captures(tree:root(), buf, row, row + 1) do
      local first_row, first, last_row, last = node:range()
      first, last = first_row < row and 0 or first, last_row > row and #line or last
      if first_row <= row and last_row >= row and first < last then
        local name = query.captures[id]
        items[#items + 1] = {
          id = id, capture = name, lang = lang, metadata = metadata, hl_group = "@" .. name .. "." .. lang,
          row = row, col = first, end_row = row, end_col = last,
        }
      end
    end
  end)
  return items
end

local function regex(buf, row, line)
  return api.nvim_buf_call(buf, function()
    local items, shown = {}, nil
    for col = 1, #line do
      local id = vim.fn.synID(row + 1, col, true)
      if id ~= shown then
        shown = id
        items[#items + 1] = { hl_group = vim.fn.synIDattr(id, "name"), row = row, col = col - 1, end_row = row }
      end
      items[#items].end_col = col
    end
    return items
  end)
end

function M.items(buf, row, line)
  local tick, syntax = api.nvim_buf_get_changedtick(buf), vim.bo[buf].syntax
  local highlighter = vim.treesitter.highlighter.active[buf]
  local parsed = highlighter ~= nil
  if cache.buf ~= buf or cache.tick ~= tick or cache.syntax ~= syntax or cache.parsed ~= parsed then
    cache = { buf = buf, tick = tick, syntax = syntax, parsed = parsed, lines = {} }
  end
  cache.lines[row] = cache.lines[row] or {
    treesitter = highlighter and treesitter(highlighter, buf, row, line) or {},
    syntax = syntax ~= "" and regex(buf, row, line) or {},
  }
  return cache.lines[row]
end

return M
