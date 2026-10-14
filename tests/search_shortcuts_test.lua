local fzf_window = require("fzf_window")
local helpers = require("helpers")
local tests = {}

tests["a shortcut without a command shows no address of its function"] = function()
  local editor = fzf_window.open(vim.uv.fs_realpath(vim.fn.tempname():match("^(.*)/")), vim.fn.tempname(), [[
    vim.keymap.set("n", "gz1", function() _G.was_run = true end, { desc = "Zebra function" })
    vim.keymap.set("n", "gz2", "<Cmd>echo 1<CR>", { desc = "Zebra command" })
    require("fzf-lua").keymaps({ query = "Zebra" })
  ]])
  fzf_window.wait_for(editor, { "Zebra function", "Zebra command" })
  local rows = vim.iter(vim.split(editor:screen(), "\n")):map(function(line)
    return line:match("(n │ gz%d.-)%s*│$")
  end):totable()
  table.sort(rows)
  helpers.equal({
    "n │ gz1            │ Zebra function                    │",
    "n │ gz2            │ Zebra command                     │ <Cmd>echo 1<CR>",
  }, rows)
  editor:type("function<CR>")
  editor:wait_for("run shortcut", function()
    return editor:run("return _G.was_run == true")
  end)
  fzf_window.quit(editor)
end

return tests
