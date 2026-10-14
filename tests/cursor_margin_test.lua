local helpers = require("helpers")
local editor = require("child_editor")
local equal = helpers.equal
local tests = {}

local setup = [[
  require("config.options")
  require("ui.cursor_margin").setup()
]]

local function open()
  local directory = vim.fn.tempname()
  local lines = {}
  for number = 1, 300 do
    lines[number] = ("line %d "):format(number) .. ("word "):rep(60)
  end
  helpers.write(directory .. "/a.txt", lines)
  local nvim = editor.open({ setup = setup, directory = directory, state = directory, arguments = { "+set nowrap", "a.txt" } })
  nvim:type("150Gzz")
  equal({ top = 137, line = 150 }, nvim:view())
  return nvim
end

local function click(nvim, button, row, column)
  nvim:mouse(button, "press", row, column)
  nvim:mouse(button, "release", row, column)
end

local first_row, last_row = 1, 28

tests["the cursor moves with a margin"] = function()
  local nvim = open()
  nvim:type("20j")
  equal({ top = 147, line = 170 }, nvim:view())
  nvim:type("30k")
  equal({ top = 136, line = 140 }, nvim:view())
  nvim:type("gg")
  equal({ top = 1, line = 1 }, nvim:view())
  nvim:close()
end

tests["a click near the edge does not scroll"] = function()
  local nvim = open()
  for _, button in ipairs({ "left", "right" }) do
    for row, line in pairs({ [first_row] = 137, [last_row] = 164 }) do
      click(nvim, button, row, 20)
      nvim:type("<Esc>")
      equal({ top = 137, line = line }, nvim:view())
    end
  end
  nvim:close()
end

tests["typing after a click near the edge does not scroll"] = function()
  local nvim = open()
  click(nvim, "left", last_row, 20)
  nvim:type("ltext ")
  nvim:type("iabc")
  equal({ top = 137, line = 164 }, nvim:view())
  nvim:type("<Esc>")
  equal({ top = 137, line = 164 }, nvim:view())
  nvim:close()
end

tests["selecting with the mouse does not scroll"] = function()
  local nvim = open()
  for _, row in ipairs({ first_row, last_row }) do
    nvim:mouse("left", "press", 14, 20)
    nvim:mouse("left", "drag", 15, 20)
    nvim:mouse("left", "drag", row, 20)
    nvim:mouse("left", "release", row, 20)
    equal(137, nvim:view().top)
    nvim:type("<Esc>")
    equal(137, nvim:view().top)
  end
  nvim:close()
end

tests["the margin comes back line by line after a click"] = function()
  local nvim = open()
  click(nvim, "left", last_row, 20)
  local tops = {}
  for step = 1, 7 do
    nvim:type("j")
    tops[step] = nvim:view().top
  end
  equal({ 138, 140, 142, 144, 146, 147, 148 }, tops)
  nvim:type("k")
  equal({ top = 148, line = 170 }, nvim:view())
  nvim:close()
end

tests["entering a window does not scroll it"] = function()
  local nvim = open()
  nvim:type(":vsplit<CR>")
  local right = nvim:run("return vim.fn.getwininfo(vim.api.nvim_get_current_win())[1].wincol")
  click(nvim, "left", first_row, right + 20)
  equal({ top = 137, line = 137 }, nvim:view())
  click(nvim, "left", last_row, 10)
  equal({ top = 137, line = 164 }, nvim:view())
  nvim:type("10k")
  nvim:type("<C-w>l")
  equal({ top = 137, line = 137 }, nvim:view())
  nvim:type("<C-w>h")
  equal({ top = 137, line = 154 }, nvim:view())
  nvim:close()
end

tests["a click near the side of an unwrapped line does not scroll"] = function()
  local nvim = open()
  local function scrolled_columns()
    return nvim:run("return vim.fn.winsaveview().leftcol")
  end
  nvim:type("120l")
  nvim:type("40h")
  local before = scrolled_columns()
  assert(before > 0)
  for _, column in ipairs({ 80, 9 }) do
    click(nvim, "left", 14, column)
    equal(before, scrolled_columns())
  end
  nvim:type("0")
  equal(0, scrolled_columns())
  nvim:close()
end

tests["a window with its own margin keeps it"] = function()
  local nvim = open()
  nvim:run("vim.wo.scrolloff = 0")
  nvim:type("H")
  equal({ top = 137, line = 137 }, nvim:view())
  nvim:type("k")
  equal({ top = 136, line = 136 }, nvim:view())
  nvim:close()
end

return tests
