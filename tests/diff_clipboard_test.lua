local api = vim.api
local editor = require("editor")
local helpers = require("helpers")
local registry = require("diff.registry")
local tests = {}

local copied = {}
vim.g.clipboard = {
  name = "test",
  copy = { ["+"] = function() end, ["*"] = function() end },
  paste = { ["+"] = function() return copied end, ["*"] = function() return copied end },
}

local function numbered(count)
  local lines = {}
  for index = 1, count do
    lines[index] = "value " .. index
  end
  return lines
end

local function opened_file(lines)
  local path = vim.fn.tempname() .. ".lua"
  helpers.write(path, lines)
  return editor.edit(path), path
end

local function shown_lines(win)
  return api.nvim_buf_get_lines(api.nvim_win_get_buf(win), 0, -1, false)
end

tests["the clipboard is compared with the whole file, which stays editable"] = function()
  vim.o.columns, vim.o.lines = 170, 40
  local lines = numbered(60)
  local buf, path = opened_file(lines)
  local before = api.nvim_list_bufs()
  local other = numbered(60)
  other[20], other[50] = "from the clipboard", "from the clipboard too"
  copied = { other, "V" }
  editor.press(" gy")
  helpers.equal(2, #api.nvim_list_tabpages())
  local left, right = unpack(api.nvim_tabpage_list_wins(0))
  helpers.equal({ buf, true, 20 }, { api.nvim_win_get_buf(right), vim.bo.modifiable, vim.fn.line(".") })
  helpers.equal(other, shown_lines(left))
  helpers.equal({ false, "nofile", "lua" }, {
    vim.bo[api.nvim_win_get_buf(left)].modifiable, vim.bo[api.nvim_win_get_buf(left)].buftype,
    vim.bo[api.nvim_win_get_buf(left)].filetype,
  })
  editor.press("]c")
  helpers.equal(50, vim.fn.line("."))
  editor.press("do")
  helpers.equal("from the clipboard too", api.nvim_get_current_line())
  helpers.equal(lines, vim.fn.readfile(path))
  editor.press("q")
  editor.wait_for("clean list of buffers", function()
    return vim.deep_equal(before, api.nvim_list_bufs())
  end)
  helpers.equal({ 1, "", buf }, { #api.nvim_list_tabpages(), vim.wo.winbar, api.nvim_get_current_buf() })
end

tests["comparing with the clipboard does not save the file"] = function()
  local buf, path = opened_file(numbered(5))
  require("config.autosave").setup()
  api.nvim_buf_set_lines(buf, 0, 1, false, { "not saved" })
  copied = { { "value 1" }, "V" }
  editor.press(" gy")
  editor.press(" gu")
  editor.press("q")
  vim.g.autosave = false
  helpers.equal({ true, numbered(5) }, { vim.bo[buf].modified, vim.fn.readfile(path) })
end

tests["a narrow screen shows the comparison in one window and the view can be switched"] = function()
  vim.o.columns, vim.o.lines = 100, 40
  opened_file(numbered(30))
  local before = api.nvim_list_bufs()
  copied = { { "value 1", "value 3" }, "V" }
  editor.press(" gy")
  local unified, split = require("diff.unified"), require("diff.split")
  local win = api.nvim_get_current_win()
  assert(unified.view(win) and #api.nvim_tabpage_list_wins(0) == 1)
  editor.press(" gu")
  assert(split.side(win) == 2 and not unified.view(win) and #api.nvim_tabpage_list_wins(0) == 2)
  editor.press(" gu")
  assert(unified.view(win) and not split.view() and #api.nvim_tabpage_list_wins(0) == 1)
  vim.cmd("tabclose")
  editor.wait_for("clean list of buffers", function()
    return vim.deep_equal(before, api.nvim_list_bufs())
  end)
end

tests["the clipboard is compared with a read-only copy of the selection"] = function()
  vim.o.columns, vim.o.lines = 170, 40
  local buf = opened_file({ "local one = 1", "local two = 2", "local three = 3" })
  local before = api.nvim_list_bufs()
  copied = { { "one = 1\r", "local TWO\r" }, "v" }
  editor.press("ggwvj$h gy")
  local left, right = unpack(api.nvim_tabpage_list_wins(0))
  helpers.equal({ "one = 1", "local TWO" }, shown_lines(left))
  helpers.equal({ "one = 1", "local two = 2" }, shown_lines(right))
  helpers.equal({ false, "lua", "n" }, { vim.bo.modifiable, vim.bo.filetype, vim.fn.mode() })
  assert(api.nvim_win_get_buf(right) ~= buf and vim.wo[right].winbar:find("Selection", 1, true))
  editor.press("q")
  editor.wait_for("clean list of buffers", function()
    return vim.deep_equal(before, api.nvim_list_bufs())
  end)
end

tests["a comparison ends when one of its windows shows something else"] = function()
  vim.o.columns, vim.o.lines = 170, 40
  local buf = opened_file(numbered(5))
  copied = { { "value 1" }, "V" }
  editor.press(" gy")
  local win = api.nvim_get_current_win()
  assert(registry.comparison_at(win))
  vim.cmd("enew")
  editor.wait_for("end of the comparison", function()
    return not registry.comparison_at(win)
  end)
  helpers.equal(nil, vim.t.tab_title)
  vim.cmd("buffer " .. buf)
  vim.wait(50)
  helpers.equal("", vim.wo.winbar)
end

tests["an empty or equal clipboard is only reported"] = function()
  opened_file(numbered(3))
  helpers.equal({
    "The clipboard is empty", "The clipboard is empty", "The clipboard is the same as the file",
    "The clipboard is the same as the selection",
  }, editor.with_messages(function()
    copied = { {}, "v" }
    editor.press(" gy")
    copied = { { "", "" }, "V" }
    editor.press("V gy")
    copied = { numbered(3), "V" }
    editor.press(" gy")
    copied = { { "value 2" }, "V" }
    editor.press("2GV gy")
  end))
  helpers.equal(1, #api.nvim_list_tabpages())
end

tests["the selection in a Markdown preview means lines of the source"] = function()
  vim.o.columns, vim.o.lines = 170, 40
  editor.close_everything()
  api.nvim_buf_set_lines(0, 0, -1, false, { "# Title", "", "Some *text*.", "", "- one", "- two" })
  vim.bo.filetype = "markdown"
  require("markdown.preview").toggle()
  copied = { { "- one" }, "V" }
  vim.fn.search("two")
  editor.press("Vk gy")
  helpers.equal({ "- one", "- two" }, api.nvim_buf_get_lines(0, 0, -1, false))
  editor.press("q")
end

return tests
