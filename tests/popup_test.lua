local dialog_rows = require("popup.dialog_rows")
local helpers = require("helpers")
local keys = require("popup.keys")
local layout = require("popup.layout")
local popup = require("popup")
local press = helpers.press
local tests = {}

local function bars(top, shown, total)
  local column = {}
  for row = 1, shown do
    column[row] = layout.scrollbar(row, top, shown, total)
  end
  return table.concat(column)
end

local function popup_text()
  assert(vim.api.nvim_win_get_config(0).relative == "editor", "no popup has the focus")
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
end

local function wait_for_popup(text)
  assert(vim.wait(1000, function()
    return vim.api.nvim_win_get_config(0).relative == "editor" and popup_text():find(text, 1, true) ~= nil
  end, 5), "no popup with " .. text)
end

tests["long lines wrap between words and keep their indent"] = function()
  helpers.equal({ "  one two", "  three", "short", "" }, layout.wrap({ "  one two three", "short", "" }, 10))
end

tests["words wider than the line are cut between characters"] = function()
  helpers.equal({ "abcde", "fgh", "ij" }, layout.wrap({ "abcdefgh ij" }, 5))
  helpers.equal({ "zażół", "ć", "日本" }, layout.wrap({ "zażółć 日本" }, 5))
end

tests["the scrollbar follows the text from the top to the bottom"] = function()
  helpers.equal("    ", bars(1, 4, 4))
  helpers.equal("▐▐  ", bars(1, 4, 10))
  helpers.equal(" ▐▐ ", bars(4, 4, 10))
  helpers.equal("  ▐▐", bars(7, 4, 10))
end

tests["colors are placed by bytes and clicks by screen columns"] = function()
  local text, spans, cells = layout.join_chunks({ { "żó ", "One" }, { "日本", "Two", "target" }, { "x", "Three" } })
  helpers.equal("żó 日本x", text)
  helpers.equal({
    { first = 0, last = 5, group = "One" }, { first = 5, last = 11, group = "Two" },
    { first = 11, last = 12, group = "Three" },
  }, spans)
  helpers.equal({ { first = 4, last = 7, target = "target" } }, cells)
end

tests["a menu opens below the pointer, then above, then beside it"] = function()
  local function place(row, col, height, rows)
    return { layout.beside({ row = row, col = col }, height, 20, rows, 100) }
  end
  helpers.equal({ 5, 9 }, place(5, 10, 8, 40))
  helpers.equal({ 26, 80 }, place(35, 95, 8, 40))
  helpers.equal({ 4, 10 }, place(10, 10, 20, 24))
  helpers.equal({ 4, 69 }, place(10, 90, 20, 24))
end

tests["a dialog stays inside a small screen"] = function()
  helpers.equal({ 40, 60, 80, 34 }, {
    layout.text_width(10, 200), layout.text_width(60, 200), layout.text_width(300, 200), layout.text_width(300, 40),
  })
  helpers.equal({ row = 10, col = 30, width = 38 }, layout.centered(20, 40, 40, 100))
  helpers.equal({ row = 0, col = 0, width = 38 }, layout.centered(20, 40, 12, 30))
end

tests["buttons that do not fit go to the next line"] = function()
  local cancel, soft, hard = { label = "Cancel" }, { label = "Soft" }, { label = "Hard" }
  helpers.equal(30, dialog_rows.buttons_width({ cancel, soft, hard }))
  helpers.equal({ { cancel, soft, hard } }, dialog_rows.split_buttons({ cancel, soft, hard }, 30))
  helpers.equal({ { cancel, soft }, { hard } }, dialog_rows.split_buttons({ cancel, soft, hard }, 29))
end

tests["shortcuts are shown with readable names"] = function()
  local hints = vim.tbl_map(keys.hint, { "d", "D", "<CR>", "<C-s>", "<S-Tab>", "<M-x>" })
  helpers.equal({ "d", "D", "Enter", "Ctrl+S", "Shift+Tab", "Alt+X" }, hints)
  helpers.equal("", keys.hint(nil))
end

tests["a menu skips repeated separators and disabled entries"] = function()
  local origin, chosen = vim.api.nvim_get_current_win(), nil
  local function choose(name)
    return function()
      chosen = { name, vim.api.nvim_get_current_win() }
    end
  end
  popup.menu({
    "-", { label = "One", key = "o", action = choose("one") }, "-", "-",
    { label = "Two", enabled = false, action = choose("two") }, { label = "Three", action = choose("three") }, "-",
  })
  helpers.equal(4, #vim.split(popup_text(), "\n"))
  press("j<CR>")
  assert(vim.wait(1000, function()
    return chosen ~= nil
  end, 5), "nothing was chosen")
  helpers.equal({ "three", origin }, chosen)
end

tests["a second question waits for the first answer"] = function()
  local origin = vim.api.nvim_get_current_win()
  popup.dialog({ title = "First question" })
  popup.dialog({ title = "Second question" })
  assert(popup_text():find("First question", 1, true))
  press("<Esc>")
  wait_for_popup("Second question")
  press("<Esc>")
  helpers.equal(origin, vim.api.nvim_get_current_win())
end

return tests
