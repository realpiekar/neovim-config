local fzf_window = require("fzf_window")
local helpers = require("helpers")
local samples = require("navigation_samples")
local tests = {}

local shop = {
  ["models.py"] = "class Invoice: pass",
  ["main.py"] = [[
    from models import Invoice

    def run():
        # an Invoice
        return Invoice()
  ]],
}

local function open_usages()
  local root = samples.project(shop)
  local editor = fzf_window.open(root, vim.fn.tempname(), [[
    vim.opt.runtimepath:append(vim.fn.stdpath("data") .. "/site")
    require("navigation").setup()
    vim.cmd.edit("main.py")
    vim.api.nvim_win_set_cursor(0, { 5, 11 })
  ]])
  editor:type("grr")
  fzf_window.wait_for(editor, { "definition", "class Invoice", "return Invoice()", "from models", "# an Invoice", "4/4", "^Q Keep as list" })
  return editor
end

local function place(editor)
  return editor:run([[
    return { vim.fs.basename(vim.api.nvim_buf_get_name(0)), vim.fn.line("."), vim.fn.col(".") }
  ]])
end

local function wait_for_place(editor, wanted)
  vim.wait(20000, function()
    return vim.deep_equal(wanted, place(editor))
  end, 20)
  helpers.equal(wanted, place(editor))
end

tests["the real window lists the usages, hides the comments and opens the chosen place"] = function()
  local editor = open_usages()
  editor:type("<C-x>")
  fzf_window.wait_for(editor, { "return Invoice()", "3/3" })
  editor:type("import")
  fzf_window.wait_for(editor, { "> import", "1/3" })
  editor:type("<CR>")
  wait_for_place(editor, { "main.py", 1, 20 })
  fzf_window.quit(editor)
end

tests["the real window keeps the usages as the quickfix list"] = function()
  local editor = open_usages()
  editor:type("<C-q>")
  vim.wait(20000, function()
    return editor:run("return vim.fn.getqflist({ title = 1 }).title") == "Usages of Invoice"
  end, 20)
  helpers.equal({ "Usages of Invoice", 4 }, editor:run([[
    return { vim.fn.getqflist({ title = 1 }).title, #vim.fn.getqflist() }
  ]]))
  fzf_window.quit(editor)
end

return tests
