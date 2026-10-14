local helpers = require("helpers")
local result_list = require("result_list")
local with_values = require("replacing").with_values

local tests = {}

local function kept(selected, items)
  local steps = {}
  with_values(package.loaded, {
    ["fzf-lua.actions"] = {
      file_edit = function(rows) table.insert(steps, "opened " .. rows[1]) end,
      file_sel_to_qf = function() vim.fn.setqflist({}, " ", { title = "Found", items = items }) end,
    },
  }, function()
    result_list.open_or_keep(selected, {})
  end)
  return steps
end

tests["a kept list shows the line of every result"] = function()
  local path = vim.fn.tempname() .. "/prices.lua"
  helpers.write(path, { "local one = 1", "  local two = 2" })
  kept({ "one", "two" }, { { filename = path, lnum = 2, col = 9, text = "" }, { filename = path, lnum = 1, col = 1, text = "known" } })
  helpers.equal({ "local two = 2", "known" }, vim.tbl_map(function(item) return item.text end, vim.fn.getqflist()))
  helpers.equal("Found", vim.fn.getqflist({ title = 1 }).title)
end

tests["one result is opened"] = function()
  helpers.equal({ "opened one" }, kept({ "one" }, {}))
end

return tests
