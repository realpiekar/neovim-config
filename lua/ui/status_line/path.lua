local fn = vim.fn
local project = require("project")
local words = require("text")
local M = {}

local known = {}

function M.split(path)
  local name = vim.fs.basename(path)
  return path:sub(1, #path - #name), name
end

function M.in_project(path)
  local key = (vim.uv.cwd() or "") .. "\n" .. path
  known[key] = known[key] or words.clean(vim.fs.relpath(project.root(), path) or fn.fnamemodify(path, ":~"))
  return M.split(known[key])
end

local function without_middle(directory, room)
  local first, rest = directory:match("^(/?[^/]+/)(.*)$")
  while rest and rest ~= "" do
    rest = rest:match("^[^/]+/(.*)$")
    local shortened = first .. "…/" .. rest
    if words.width(shortened) <= room then
      return shortened
    end
  end
  return directory ~= "" and words.width("…/") <= room and "…/" or ""
end

function M.shorten(directory, name, room)
  local room_for_directory = room - words.width(name)
  if words.width(directory) > room_for_directory then
    directory = without_middle(directory, room_for_directory)
  end
  return directory, words.shorten(name, math.max(room, 1))
end

return M
