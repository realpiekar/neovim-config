local helpers = require("helpers")
local plans = require("replace.plan")
local search = require("replace.search")
local time_slices = require("time_slices")

local M = {}

package.loaded["nvim-web-devicons"] = package.loaded["nvim-web-devicons"] or {
  get_icon = function()
    return "x", "Normal"
  end,
}

function M.write_bytes(path, bytes)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local file = assert(io.open(path, "wb"))
  file:write(bytes)
  file:close()
  return path
end

function M.read_bytes(path)
  local file = assert(io.open(path, "rb"))
  local bytes = file:read("*a")
  file:close()
  return bytes
end

function M.project(files)
  local folder = vim.fn.tempname()
  vim.fn.mkdir(folder, "p")
  folder = vim.uv.fs_realpath(folder)
  for name, bytes in pairs(files) do
    M.write_bytes(folder .. "/" .. name, bytes)
  end
  return folder
end

function M.in_slices(work)
  return helpers.await(function(done)
    time_slices.run(work, done)
  end)
end

function M.find(folder, query, replacement, options)
  local request = vim.tbl_extend("error", options or {}, { query = query, cwd = folder })
  request.scope, request.filter = request.scope or {}, request.filter or ""
  return M.in_slices(function()
    return search.run({
      options = request, replacement = replacement, is_structural = request.is_structural,
      buffer_of = function() end,
    })
  end)
end

function M.plan(folder, query, replacement, options)
  local result = M.find(folder, query, replacement, options)
  assert(not result.problem, result.problem)
  return M.in_slices(function()
    return plans.new(result.files)
  end), result
end

return M
