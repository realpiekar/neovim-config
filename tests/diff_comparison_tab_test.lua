local api = vim.api
local comparison_tab = require("diff.comparison_tab")
local editor = require("editor")
local helpers = require("helpers")
local registry = require("diff.registry")
local split_diff = require("diff.split")
local unified_diff = require("diff.unified")
local tests = {}

package.loaded["nvim-web-devicons"] = package.loaded["nvim-web-devicons"] or {
  get_icon = function()
    return "x", "Normal"
  end,
}

local function changed_file()
  local dir = helpers.empty_repo()
  helpers.write(dir .. "/file.lua", { "one", "two", "three" })
  helpers.commit(dir, "Create")
  helpers.write(dir .. "/file.lua", { "one", "TWO", "three" })
  return dir .. "/file.lua"
end

tests["the layout follows the width of the screen"] = function()
  local columns = vim.o.columns
  vim.o.columns = 160
  helpers.equal("split", comparison_tab.fitting_layout())
  vim.o.columns = 159
  helpers.equal("unified", comparison_tab.fitting_layout())
  vim.o.columns = columns
end

tests["the panel changes its layout and closes with the keys of every comparison"] = function()
  editor.edit(changed_file())
  editor.press(" gv")
  editor.wait_for("unified layout", function()
    return unified_diff.view(api.nvim_get_current_win()) ~= nil
  end)
  local win, panel = api.nvim_get_current_win(), registry.current_panel()
  assert(panel and registry.comparison_at(win) == panel)
  helpers.equal(nil, registry.comparison_at(panel.panel_win))
  editor.press(" gu")
  editor.wait_for("split layout", function()
    return split_diff.side(win) == 2
  end)
  editor.press("q")
  helpers.equal(1, #api.nvim_list_tabpages())
  helpers.equal(nil, registry.current_comparison())
end

tests["without a comparison there is no layout to change and q records a macro"] = function()
  editor.close_everything()
  helpers.equal({ "No diff panel in this tab" }, editor.with_messages(function()
    editor.press(" gu")
  end))
  editor.press("qa")
  helpers.equal("a", vim.fn.reg_recording())
  editor.press("q")
  helpers.equal("", vim.fn.reg_recording())
end

tests["a title left in a window without a comparison is cleared"] = function()
  editor.close_everything()
  comparison_tab.set_title(0, "100%", "file")
  assert(vim.wo.winbar:find("100%%", 1, true))
  vim.cmd("new")
  editor.wait_for("window without a title", function()
    return vim.iter(api.nvim_list_wins()):all(function(win)
      return vim.wo[win].winbar == ""
    end)
  end)
end

return tests
