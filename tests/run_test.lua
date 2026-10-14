local helpers = require("helpers")
local leftovers = require("leftovers")
local tests = {}

local runner = vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2))) .. "/run.lua"

local function is_shared_by_all_editors(path)
  return vim.startswith(vim.fs.basename(path), "nvim.")
end

tests["a suite leaves nothing of its own in the temporary folder"] = function()
  local left = leftovers.of({ vim.v.progpath, "--clean", "--headless", "-l", runner, "--suite", "tab_bar" })
  helpers.equal({}, vim.iter(left):filter(function(path)
    return not is_shared_by_all_editors(path)
  end):totable())
end

tests["a suite keeps its state away from the editor of the user"] = function()
  local temporary_folder = vim.fs.dirname(vim.fn.tempname())
  assert(vim.startswith(vim.fn.stdpath("state"), temporary_folder .. "/"), vim.fn.stdpath("state"))
end

return tests
