local helpers = require("helpers")
local layout = require("markdown.layout")
local preview = require("markdown.preview")
local api = vim.api
local tests = {}

local function text_of(line)
  local parts = {}
  for index, span in ipairs(line.spans) do
    parts[index] = span.text
  end
  return table.concat(parts)
end

local function buffer(source)
  local buf = api.nvim_create_buf(true, false)
  api.nvim_buf_set_lines(buf, 0, -1, false, source)
  return buf
end

local function render(source, width)
  local buf = buffer(source)
  local lines, errors = layout.render(buf, width or 60)
  api.nvim_buf_delete(buf, { force = true })
  assert(#errors == 0, errors[1])
  return vim.tbl_map(text_of, lines), lines
end

local function same(got, want)
  assert(vim.deep_equal(got, want), "got " .. vim.inspect(got) .. "\nwant " .. vim.inspect(want))
end

local function open(source)
  local buf = buffer(source)
  api.nvim_win_set_buf(0, buf)
  vim.bo[buf].filetype = "markdown"
  return buf
end

tests["underscores inside words stay"] = function()
  same(render({ "IMG_9546.jpg, IMG_9547.jpg and snake_case_name, _emphasis_" }), {
    "IMG_9546.jpg, IMG_9547.jpg and snake_case_name, emphasis",
  })
end

tests["a long address does not wrap the line early"] = function()
  local address = "https://example.com/" .. ("long/"):rep(30)
  same(render({ "See the [guide](" .. address .. ") and keep reading on the same line." }), {
    "See the guide and keep reading on the same line.",
  })
end

tests["a line break inside a table cell"] = function()
  same(render({ "| A | B |", "|---|--:|", "| x<br>y | 1 |", "| z | 20 |" }), {
    "┌───┬────┐", "│ A │  B │", "├───┼────┤", "│ x │  1 │", "│ y │    │", "├───┼────┤", "│ z │ 20 │", "└───┴────┘",
  })
end

tests["nested lists, tasks and quotes"] = function()
  same(render({ "1. one", "   - two", "2. [x] done", "", "> [!NOTE]", "> text" }), {
    "1. one", "   ◦ two", "2. 󰱒 done", "", "▎ 󰋽 Note", "▎ text",
  })
end

tests["long code wraps at a space and loses nothing"] = function()
  local command = "run --first-option value --second-option value --third"
  local shown = render({ "```sh", command, "```" }, 40)
  local joined = table.concat(shown):gsub("↪ ", ""):gsub("^%s+", "")
  assert(joined == command, joined)
  assert(#shown > 3, "the command was not wrapped")
end

tests["unknown tags stay visible and comments do not"] = function()
  same(render({ "Use <repo> here<!-- hidden -->." }), { "Use <repo> here." })
end

tests["a failing block is shown as its source"] = function()
  local grid = require("markdown.table")
  local original = grid.render
  grid.render = function()
    error("broken")
  end
  local buf = buffer({ "before", "", "| A |", "|---|", "| x |" })
  local lines, errors = layout.render(buf, 60)
  grid.render = original
  api.nvim_buf_delete(buf, { force = true })
  same(vim.tbl_map(text_of, lines), { "before", "", "| A |", "|---|", "| x |" })
  assert(#errors == 1)
end

tests["rows never go backwards"] = function()
  local _, lines = render({ "# A", "", "text", "more", "", "- a", "- b", "", "```", "x", "```", "", "| T |", "|---|", "| 1 |" })
  local row = 0
  for _, line in ipairs(lines) do
    assert(line.row >= row, ("row %d after %d"):format(line.row, row))
    row = line.row
  end
end

tests["opening and closing leaves the source as it was"] = function()
  local source = { "# Title", "" }
  for index = 1, 80 do
    vim.list_extend(source, { ("Paragraph %d with **bold** text."):format(index), "" })
  end
  local buf = open(source)
  api.nvim_win_set_cursor(0, { 91, 10 })
  local view, tick, number = vim.fn.winsaveview(), api.nvim_buf_get_changedtick(buf), vim.wo.number
  preview.toggle()
  assert(preview.is_preview(0) and not vim.bo.modifiable)
  assert(api.nvim_get_current_line():find("Paragraph 45 with bold text.", 1, true), api.nvim_get_current_line())
  assert(preview.source_line(0, api.nvim_win_get_cursor(0)[1]) == 91)
  preview.toggle()
  assert(api.nvim_get_current_buf() == buf)
  same(vim.fn.winsaveview(), view)
  same({ api.nvim_buf_get_changedtick(buf), vim.wo.number }, { tick, number })
  same(api.nvim_buf_get_lines(buf, 0, -1, false), source)
  api.nvim_buf_delete(buf, { force = true })
end

tests["a link to a heading jumps to it"] = function()
  local source = { "[go](#second-part)", "" }
  for index = 1, 60 do
    vim.list_extend(source, { "filler " .. index, "" })
  end
  vim.list_extend(source, { "## Second part!", "", "end" })
  local buf = open(source)
  preview.toggle()
  helpers.press("<CR>")
  assert(api.nvim_get_current_line() == "Second part!", api.nvim_get_current_line())
  preview.toggle()
  api.nvim_buf_delete(buf, { force = true })
end

return tests
