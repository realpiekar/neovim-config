local M = {}

local kind_width, name_width, container_width = 9, 30, 24
local layout = "\27[90m%s\27[m\t%s\t\27[36m%s\27[m\t\27[90m%s:%d:%d\27[m"
local shape = "^\27%[90m(%a+) *\27%[m\t([^\t]-) *\t\27%[36m([^\t]-) *\27%[m\t\27%[90m(.+):(%d+):(%d+)\27%[m$"

local function fill(text, width)
  return text .. (" "):rep(width - vim.api.nvim_strwidth(text))
end

function M.format(definition, path)
  return layout:format(
    fill(definition.kind, kind_width),
    fill(definition.name, name_width),
    fill(definition.container, container_width),
    path,
    definition.row + 1,
    definition.column + 1
  )
end

function M.name(line)
  return line:match("\t([^\t]-) *\t") or ""
end

function M.path(line)
  return line:match(".*\27%[90m(.+):%d+:%d+\27%[m$")
end

function M.parse(line)
  local kind, name, container, path, row, column = line:match(shape)
  if not kind then
    return nil
  end
  return {
    kind = kind,
    name = name,
    container = container,
    path = path,
    row = tonumber(row) - 1,
    column = tonumber(column) - 1,
    end_column = tonumber(column) - 1 + #name,
  }
end

return M
