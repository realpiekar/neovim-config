local api = vim.api
local extract = require("symbols.build.extract")
local languages = require("symbols.languages")
local M = {}

local function language_of(buf)
  local filetype = vim.bo[buf].filetype
  return vim.treesitter.language.get_lang(filetype) or filetype
end

local function surrounds(outer, inner)
  return inner.to <= outer.to and (outer.from < inner.from or inner.to < outer.to)
end

local function add_places(definitions)
  local around = {}
  for _, definition in ipairs(definitions) do
    while #around > 0 and not surrounds(around[#around].span, definition.span) do
      table.remove(around)
    end
    definition.depth = #around
    if #around > 0 then
      definition.container = table.concat(vim.tbl_map(function(outer)
        return outer.name
      end, around), ".")
    end
    table.insert(around, definition)
  end
  return definitions
end

function M.is_available(buf)
  local language = language_of(buf)
  return vim.list_contains(languages.all, language) and vim.treesitter.language.add(language) == true
end

function M.read(buf)
  local source = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
  return add_places(extract.definitions(source, language_of(buf), { keeps_local_functions = true }))
end

return M
