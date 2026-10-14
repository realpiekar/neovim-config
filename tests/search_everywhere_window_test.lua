local fzf_window = require("fzf_window")
local helpers = require("helpers")
local tests = {}

local function open_files()
  local folder = vim.fn.tempname()
  local project = folder .. "/project"
  for _, name in ipairs({ "one", "two", "three" }) do
    helpers.write(("%s/src/%s.lua"):format(project, name), { "return " .. name })
  end
  return fzf_window.open(project, folder .. "/state", [[
    vim.api.nvim_create_user_command("ShowOne", function() vim.g.ran_command = true end, {})
    require("ui.search.everywhere").open()
  ]])
end

local function opened_file(editor)
  local name
  vim.wait(20000, function()
    name = editor:run("return vim.fs.basename(vim.api.nvim_buf_get_name(0))")
    return name:find("%.lua$") ~= nil
  end, 20)
  return name
end

tests["the real window finds a file by name and opens it"] = function()
  local editor = open_files()
  fzf_window.wait_for(editor, { "one.lua", "two.lua", "three.lua" })
  editor:type("two")
  fzf_window.wait_for(editor, { "> two", "1/1" })
  editor:type("<CR>")
  helpers.equal("two.lua", opened_file(editor))
  fzf_window.quit(editor)
end

tests["Enter right after the text opens what was typed, not a row of the previous list"] = function()
  local editor = open_files()
  fzf_window.wait_for(editor, { "one.lua" })
  editor:type(">ShowOne")
  fzf_window.wait_for(editor, { "> >ShowOne", "ShowOne  :ShowOne" })
  editor:type("<C-u>three<CR>")
  helpers.equal("three.lua", opened_file(editor))
  helpers.equal(vim.NIL, editor:run("return vim.g.ran_command"))
  fzf_window.quit(editor)
end

return tests
