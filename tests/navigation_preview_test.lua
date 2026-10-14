local editor = require("editor")
local helpers = require("helpers")
local preview = require("navigation.preview")
local samples = require("navigation_samples")

local api = vim.api
local tests = {}

local shop = {
  ["shop/models.py"] = [[
    import os

    # Pays the invoice.
    # It never fails.
    @traced
    def «pay»(amount):
        total = amount

        return total

    LIMIT = 3
  ]],
  ["shop/main.py"] = [[
    from shop.models import pay

    def run():
        missing()
        return ‹pay›(1)
  ]],
}

local function shown_windows()
  return vim.tbl_filter(function(win)
    return api.nvim_win_get_config(win).relative ~= ""
  end, api.nvim_list_wins())
end

local function shown_lines(win)
  return api.nvim_win_call(win, function()
    return api.nvim_buf_get_lines(0, vim.fn.line("w0") - 1, vim.fn.line("w$"), false)
  end)
end

local function in_shop(row, column, act)
  editor.in_folder((samples.project(shop)), function()
    editor.edit("shop/main.py")
    api.nvim_win_set_cursor(0, { row, column })
    act()
  end)
end

tests["the preview holds the whole function with its notes and closes on moving"] = function()
  in_shop(5, 11, function()
    preview.show()
    local win = assert(shown_windows()[1], "no preview is shown")
    helpers.equal({
      "# Pays the invoice.", "# It never fails.", "@traced", "def pay(amount):", "    total = amount", "", "    return total",
    }, shown_lines(win))
    helpers.equal(" shop/models.py:6 ", api.nvim_win_get_config(win).title[1][1])
    assert(vim.treesitter.highlighter.active[api.nvim_win_get_buf(win)], "the preview has no colors")
    api.nvim_win_set_cursor(0, { 4, 0 })
    api.nvim_exec_autocmds("CursorMoved", {})
    editor.wait_for("end of the preview", function()
      return not shown_windows()[1]
    end)
  end)
end

tests["the second press enters the preview and Enter opens the file at that place"] = function()
  in_shop(5, 11, function()
    preview.show()
    preview.show()
    helpers.equal(shown_windows()[1], api.nvim_get_current_win())
    helpers.equal({ 6, 4 }, api.nvim_win_get_cursor(0))
    editor.press("j<CR>")
    helpers.equal({}, shown_windows())
    helpers.equal("models.py", vim.fs.basename(api.nvim_buf_get_name(0)))
    helpers.equal({ 7, 4 }, api.nvim_win_get_cursor(0))
  end)
end

tests["q closes the preview and leaves the cursor in the file"] = function()
  in_shop(5, 11, function()
    preview.show()
    preview.show()
    editor.press("q")
    helpers.equal({}, shown_windows())
    helpers.equal({ 5, 11 }, api.nvim_win_get_cursor(0))
  end)
end

tests["a name defined outside the project is looked up in the help"] = function()
  local looked_up = {}
  api.nvim_create_user_command("LookUp", function(command)
    table.insert(looked_up, command.args)
  end, { nargs = 1 })
  vim.keymap.set("n", "K", preview.show)
  in_shop(4, 4, function()
    vim.bo.keywordprg = ":LookUp"
    editor.press("K")
    api.nvim_win_set_cursor(0, { 3, 1 })
    editor.press("K")
    helpers.equal({ "missing", "def" }, looked_up)
    helpers.equal({}, shown_windows())
  end)
  vim.keymap.del("n", "K")
  api.nvim_del_user_command("LookUp")
end

return tests
