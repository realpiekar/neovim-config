local helpers = require("helpers")
local child_editor = require("child_editor")
local indent_guides = require("ui.indent_guides")
local with_values = require("replacing").with_values
local api = vim.api
local tests = {}

local code = { "local function sum(a, b)", "  if a then", "    return a + b", "  end", "end" }

local function open_buffer(lines, filetype)
  vim.cmd.tabnew()
  local buf = api.nvim_get_current_buf()
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = filetype
  vim.bo[buf].modified = false
  return buf, api.nvim_get_current_win()
end

local function use_editor_options()
  require("config.options")
end

local function has_guides(win)
  return indent_guides.config.filter(api.nvim_win_get_buf(win), win)
end

tests["code in an ordinary window has guides"] = function()
  local _, win = open_buffer(code, "lua")
  assert(has_guides(win))
end

tests["prose, unknown text and big files have no guides"] = function()
  for _, filetype in ipairs({ "markdown", "text", "help", "gitcommit", "bigfile", "" }) do
    local _, win = open_buffer(code, filetype)
    assert(not has_guides(win), filetype)
  end
end

tests["special buffers and floating windows have no guides"] = function()
  local buf, win = open_buffer(code, "lua")
  local float = api.nvim_open_win(buf, false, { relative = "editor", row = 1, col = 1, width = 20, height = 5 })
  assert(has_guides(win) and not has_guides(float))
  vim.bo[buf].buftype = "nofile"
  assert(not has_guides(win))
end

tests["a file shown in a diff keeps its guides only in the ordinary window"] = function()
  use_editor_options()
  local base = open_buffer({ "local total = 1" }, "lua")
  local buf, ordinary = open_buffer(code, "lua")
  vim.cmd.vsplit()
  local compared = api.nvim_get_current_win()
  require("diff.unified").show(compared, base)
  assert(has_guides(ordinary) and not has_guides(compared))
  require("diff.unified").close(compared)
  assert(has_guides(compared))
  helpers.equal(buf, api.nvim_win_get_buf(compared))
end

tests["both sides of a split diff have no guides"] = function()
  use_editor_options()
  local _, left = open_buffer({ "local total = 1" }, "lua")
  vim.cmd.vnew()
  local right = api.nvim_get_current_win()
  api.nvim_buf_set_lines(0, 0, -1, false, code)
  vim.bo.filetype = "lua"
  require("diff.split").open(left, right)
  assert(not has_guides(left) and not has_guides(right))
  require("diff.split").close(right)
  assert(has_guides(left) and has_guides(right))
end

tests["guides are drawn with the step of the file and the option stays untouched"] = function()
  local buf, win = open_buffer(code, "lua")
  vim.bo[buf].shiftwidth = 4
  local drawn_with, fails = {}, false
  local guides = { on_win = function()
    table.insert(drawn_with, vim.bo[buf].shiftwidth)
    assert(not fails, "cannot draw")
  end }
  with_values(package.loaded, { ["snacks.indent"] = guides, ["snacks.scope"] = { IdentScope = {} } }, function()
    indent_guides.config.config()
  end)
  local draw = guides.on_win
  draw(win, buf, 1, #code)
  fails = true
  local ok, problem = pcall(draw, win, buf, 1, #code)
  helpers.equal({ 2, 2 }, drawn_with)
  helpers.equal(4, vim.bo[buf].shiftwidth)
  assert(not ok and problem:find("cannot draw"))
end

local longer_than_scope_delay_ms = 60

local function highlighted_guides(editor)
  return editor:run([[
    vim.cmd.redraw()
    local color = vim.api.nvim_get_hl(0, { name = "SnacksIndentScope", link = false }).fg
    local found = {}
    for row = 1, vim.fn.line("$") do
      for column = 0, 20 do
        local cell = vim.api.nvim__inspect_cell(1, row - 1, column)
        if cell[1] == "▏" and cell[2].foreground == color then
          table.insert(found, row .. ":" .. column)
        end
      end
    end
    return table.concat(found, " ")
  ]])
end

local function expect_highlighted(filetype, text, expected)
  local snacks_folder = vim.fn.stdpath("data") .. "/lazy/snacks.nvim"
  assert(vim.uv.fs_stat(snacks_folder), "snacks.nvim is not installed")
  child_editor.with_screen(vim.split(text, "\n"), function(editor)
    editor:run([[
      local snacks_folder, filetype = ...
      vim.opt.rtp:append(snacks_folder)
      vim.o.termguicolors, vim.bo.filetype = true, filetype
      vim.api.nvim_set_hl(0, "SnacksIndentScope", { fg = "#123456" })
      require("snacks").setup({ indent = require("ui.indent_guides").config })
      Snacks.indent.enable()
    ]], snacks_folder, filetype)
    for lnum, guides in vim.spairs(expected) do
      editor:run("vim.api.nvim_win_set_cursor(0, { ..., 0 })", lnum)
      editor:type("<End>")
      vim.wait(longer_than_scope_delay_ms)
      local shown
      vim.wait(5000, function()
        shown = highlighted_guides(editor)
        return shown == guides
      end, 10)
      assert(shown == guides, ("line %d in %s: expected %q, got %q"):format(lnum, filetype, guides, shown))
    end
  end)
end

tests["behind a Python loop the guide of the block around it is highlighted"] = function()
  local function_body = "2:0 3:0 4:0 5:0 6:0 7:0 8:0 9:0"
  expect_highlighted("python", table.concat({
    "def f(xs):", "    for x in xs:", "        if x:", "            a(x)", "        b(x)", "", "    c([", "        1,",
    "    ])", "f(1)",
  }, "\n"), {
    [2] = "3:4 4:4 5:4 6:4", [4] = "4:8", [5] = "3:4 4:4 5:4 6:4", [6] = function_body, [7] = "8:4", [9] = "8:4", [10] = "",
  })
  expect_highlighted("python", table.concat({
    "def f(xs):", "    for x in xs:", "        b(x)", "    c()", "    for x in xs:", "        b(x)", "", "    return 1", "    d()",
  }, "\n"), { [3] = "3:4", [4] = function_body, [7] = function_body, [8] = function_body, [9] = function_body })
end

tests["a line that closes a block still highlights its guide"] = function()
  expect_highlighted("lua", "function f()\n  while a do\n    b()\n  end\n  c()\nend", {
    [4] = "3:2", [5] = "2:0 3:0 4:0 5:0",
  })
  expect_highlighted("javascript", "function f() {\n  while (a) {\n    b()\n  }\n  if (a)\n    b()\n  c()\n}", {
    [4] = "3:2", [7] = "2:0 3:0 4:0 5:0 6:0 7:0", [8] = "2:0 3:0 4:0 5:0 6:0 7:0",
  })
  expect_highlighted("yaml", "a:\n  b:\n    c: 1\n  d: 2\n  e: 3", { [3] = "3:2", [4] = "2:0 3:0 4:0 5:0" })
end

return tests
