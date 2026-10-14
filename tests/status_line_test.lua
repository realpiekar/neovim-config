local branch_bar = require("ui.branch_bar")
local editor = require("editor")
local helpers = require("helpers")
local layout = require("ui.status_line.layout")
local status_line = require("ui.status_line")
local unified_diff = require("diff.unified")
local api, equal = vim.api, helpers.equal
local tests = {}

require("config.options")
vim.cmd("filetype plugin on")
vim.o.laststatus, vim.o.swapfile = 2, false
status_line.setup()

local branch = "\u{e725} main"

local function evaluate(win)
  win = win or api.nvim_get_current_win()
  return api.nvim_eval_statusline(vim.wo[win].statusline, { winid = win, maxwidth = api.nvim_win_get_width(win) }).str
end

local function shown(win)
  return vim.split(vim.trim(evaluate(win)), "%s%s+")
end

local function in_project(name, lines, action)
  local root = helpers.empty_repo()
  helpers.write(root .. "/" .. name, lines)
  editor.in_folder(root, function()
    vim.cmd.edit(vim.fn.fnameescape(name))
    action()
  end)
end

local function shown_with_width(columns)
  local win = api.nvim_get_current_win()
  api.nvim_win_set_width(win, columns)
  equal(columns, api.nvim_win_get_width(win))
  return shown(win)
end

local function open_popup()
  local buf = api.nvim_create_buf(false, true)
  return api.nvim_open_win(buf, true, { relative = "editor", row = 1, col = 1, width = 9, height = 2 })
end

tests["the active window shows its parts, another one only its name"] = function()
  in_project("src/a.lua", { "one", "two" }, function()
    local above = api.nvim_get_current_win()
    vim.cmd("split")
    equal({ "src/a.lua", "1:1", "Lua", "Terminal" }, shown())
    equal({ "src/a.lua" }, shown(above))
    vim.cmd.wincmd("k")
    equal({ "src/a.lua", "1:1", "Lua" }, shown())
  end)
end

tests["a popup leaves the line of the window under it as it was"] = function()
  in_project("a.lua", { "one" }, function()
    local win = api.nvim_get_current_win()
    api.nvim_exec_autocmds("WinEnter", {})
    local before, popup = shown(win), open_popup()
    local under_popup = shown(win)
    api.nvim_win_close(popup, true)
    equal({ { "a.lua", "1:1", "Lua", "Terminal" }, before }, { before, under_popup })
  end)
end

tests["the branch and the terminals are only in the bottom right corner"] = function()
  in_project("100%.txt", { "one" }, function()
    local item = branch_bar.item
    branch_bar.item = function()
      return { text = " " .. branch .. " ", click = "v:lua.click_branch" }
    end
    vim.cmd("split | vsplit | wincmd h")
    local corner = vim.fn.win_getid(vim.fn.winnr("$"))
    local with_items = vim.tbl_filter(function(win)
      return vim.list_contains(shown(win), "Terminal")
    end, api.nvim_tabpage_list_wins(0))
    local items = shown(corner)
    vim.g.statusline_winid = corner
    local line = status_line.render()
    branch_bar.item = item
    equal({ { corner }, { "100%.txt", branch, "Terminal" } }, { with_items, items })
    assert(line:find("%@v:lua.click_branch@ " .. branch .. " %X", 1, true), line)
    assert(line:find("%@v:lua.require'ui.terminal'.click_toggle@ Terminal %X", 1, true), line)
  end)
end

tests["lists and the start screen have no position"] = function()
  in_project("a.txt", { "one" }, function()
    vim.cmd("enew | setlocal buftype=nofile filetype=snacks_dashboard")
    equal({ "Terminal" }, shown())
    vim.bo.filetype = "change-list"
    equal({ "Changed files", "Terminal" }, shown())
  end)
end

tests["the quickfix window uses the common line"] = function()
  in_project("a.txt", { "word" }, function()
    vim.fn.setqflist({}, " ", { title = ":grep word", items = { { text = "word" } } })
    vim.cmd.copen()
    equal({ "Quickfix: grep word", "1:1", "Terminal" }, shown())
  end)
end

tests["both sides of a diff show the position, their names are above them"] = function()
  in_project("a.lua", { "one", "two" }, function()
    local win, base = api.nvim_get_current_win(), api.nvim_create_buf(false, true)
    api.nvim_buf_set_lines(base, 0, -1, false, { "one" })
    unified_diff.show(win, base)
    vim.bo.modified = true
    local active = shown()
    vim.cmd("vsplit | enew!")
    local other = shown(win)
    unified_diff.close(win)
    equal({ { "●", "1:1", "All", "Terminal" }, { "●", "1:1", "All" } }, { active, other })
  end)
end

tests["parts disappear in a fixed order"] = function()
  local names = {
    "selection", "search", "position", "line_ending", "encoding", "indentation", "final_newline", "percentage", "language",
  }
  local items, lost = {}, {}
  for index, name in ipairs(names) do
    items[index] = { name = name, text = "12345" }
  end
  for room = 5 * #names - 1, 0, -5 do
    local left = vim.tbl_map(function(item)
      return item.name
    end, layout.fit(items, { name = "" }, room + 2))
    for _, name in ipairs(names) do
      if not vim.list_contains(left, name) and not vim.list_contains(lost, name) then
        lost[#lost + 1] = name
      end
    end
  end
  equal({
    "language", "percentage", "final_newline", "indentation", "encoding", "line_ending", "search", "position", "selection",
  }, lost)
end

tests["a narrow window keeps the name and the terminals"] = function()
  in_project("src/deep/code/report.py", { "one", "  two" }, function()
    vim.cmd("setlocal fileformat=dos filetype=python nomodified | vsplit")
    local lines = { shown_with_width(68) }
    for _, columns in ipairs({ 67, 59, 49, 43, 30, 29, 20 }) do
      lines[#lines + 1] = shown_with_width(columns)
    end
    equal({
      { "src/deep/code/report.py", "1:1", "CRLF", "2 spaces", "Python", "Terminal" },
      { "src/deep/code/report.py", "1:1", "CRLF", "2 spaces", "Terminal" },
      { "src/deep/code/report.py", "1:1", "CRLF", "Terminal" },
      { "src/deep/code/report.py", "1:1", "Terminal" },
      { "src/…/code/report.py", "1:1", "Terminal" },
      { "report.py", "1:1", "Terminal" },
      { "src/…/report.py", "Terminal" },
      { "repo….py", "Terminal" },
    }, lines)
  end)
end

tests["every colour of the line is readable in both themes"] = function()
  for _, theme in ipairs({ "plain_light", "plain_dark" }) do
    vim.cmd.colorscheme(theme)
    for _, line in ipairs({ "StatusLine", "StatusLineNC" }) do
      local background = api.nvim_get_hl(0, { name = line }).bg
      for _, group in ipairs({ line, "StatusLineMuted", "StatusLineNotice" }) do
        local found = helpers.contrast(api.nvim_get_hl(0, { name = group }).fg, background)
        assert(found >= 4.5, ("%s on %s in %s: %.2f"):format(group, line, theme, found))
      end
    end
  end
end

return tests
