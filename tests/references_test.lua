local editor = require("editor")
local helpers = require("helpers")
local references = require("ui.references")
local occurrences = require("occurrences")
local api, press = vim.api, helpers.press
local tests = {}

local ns = api.nvim_create_namespace("references")
local delay = 120
local find_occurrences = occurrences.find

local function open_buffer(lines)
  references.setup()
  occurrences.find = find_occurrences
  vim.cmd.enew({ bang = true })
  local buf = api.nvim_get_current_buf()
  vim.bo[buf].filetype = "sample"
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  return buf
end

local function answer_with(places)
  occurrences.find = function()
    return places
  end
end

local function place(row, column, end_column, write)
  return { row = row, column = column, end_column = end_column, write = write or false }
end

local function move_to(line, column)
  api.nvim_win_set_cursor(0, { line, column })
  api.nvim_exec_autocmds("CursorMoved", {})
end

local function highlighted(buf)
  return vim.tbl_map(function(mark)
    return { mark[2], mark[3], mark[4].end_col, mark[4].hl_group }
  end, api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true }))
end

local function rest(buf)
  vim.wait(1000, function()
    return highlighted(buf)[1] ~= nil
  end, 5)
  return highlighted(buf)
end

local function stay_dark(buf)
  vim.wait(2 * delay)
  helpers.equal({}, highlighted(buf))
end

local total = { place(0, 6, 11, true), place(1, 0, 5), place(2, 7, 12) }
local total_lines = { "local total = 1", "total(other)", "return total" }

local function open_total()
  local buf = open_buffer(total_lines)
  answer_with(total)
  return buf
end

tests["the places light up when the cursor rests, writes in their own color"] = function()
  local buf = open_total()
  move_to(1, 7)
  helpers.equal({}, highlighted(buf))
  helpers.equal({
    { 0, 6, 11, "LspReferenceWrite" }, { 1, 0, 5, "LspReferenceText" }, { 2, 7, 12, "LspReferenceText" },
  }, rest(buf))
end

tests["the highlighting stays on the places and disappears outside them at once"] = function()
  local buf = open_total()
  move_to(1, 7)
  local shown = rest(buf)
  move_to(3, 11)
  helpers.equal(shown, highlighted(buf))
  move_to(2, 5)
  stay_dark(buf)
end

tests["the highlighting follows changes of the text"] = function()
  local buf = open_total()
  move_to(3, 7)
  rest(buf)
  api.nvim_buf_set_lines(buf, 0, 0, false, { "" })
  api.nvim_exec_autocmds("TextChanged", {})
  helpers.equal({ 1, 6, 11, "LspReferenceWrite" }, highlighted(buf)[1])
  answer_with({ place(3, 7, 12) })
  vim.wait(2 * delay, function()
    return #highlighted(buf) == 1
  end, 5)
  helpers.equal({ { 3, 7, 12, "LspReferenceText" } }, highlighted(buf))
end

tests["nothing lights up when the text, the cursor or the window has changed in the meantime"] = function()
  local buf = open_total()
  move_to(1, 7)
  api.nvim_buf_set_lines(buf, -1, -1, false, { "" })
  stay_dark(buf)
  move_to(1, 7)
  api.nvim_win_set_cursor(0, { 1, 8 })
  stay_dark(buf)
  move_to(1, 7)
  vim.cmd("split")
  stay_dark(buf)
  vim.cmd("close")
end

tests["an empty answer is not replaced with equal words"] = function()
  local buf = open_total()
  answer_with({})
  move_to(1, 7)
  stay_dark(buf)
  answer_with(nil)
  move_to(1, 6)
  helpers.equal(3, #rest(buf))
end

tests["only code of a reasonable length lights up"] = function()
  local buf = open_total()
  for filetype, count in pairs({ [""] = 0, markdown = 0, text = 0, gitcommit = 0, lua = 3 }) do
    vim.bo[buf].filetype = filetype
    move_to(1, 7)
    vim.wait(2 * delay)
    helpers.equal(count, #highlighted(buf))
  end
  api.nvim_buf_set_lines(buf, -1, -1, false, vim.split(("\n"):rep(1997), "\n"))
  move_to(1, 7)
  stay_dark(buf)
end

tests["lists stay dark and revisions of files light up"] = function()
  for name, count in pairs({ ["change-list:///repo/.git//1"] = 0, ["changes:///repo/.git//HEAD:src/total.lua"] = 3 }) do
    local buf = open_total()
    vim.bo[buf].buftype = "nowrite"
    api.nvim_buf_set_name(buf, name)
    move_to(1, 7)
    vim.wait(2 * delay)
    helpers.equal(count, #highlighted(buf))
    vim.cmd("bwipeout!")
  end
end

tests["names of real code light up and keywords stay dark"] = function()
  local buf = open_buffer({ "local total = 1", "total = total + other" })
  vim.bo[buf].filetype = "lua"
  move_to(1, 1)
  stay_dark(buf)
  move_to(1, 6)
  helpers.equal({
    { 0, 6, 11, "LspReferenceWrite" }, { 1, 0, 5, "LspReferenceWrite" }, { 1, 8, 13, "LspReferenceText" },
  }, rest(buf))
end

tests["an error is reported once"] = function()
  open_total()
  local asked = 0
  occurrences.find = function()
    asked = asked + 1
    error("broken query")
  end
  local shown = editor.with_messages(function()
    for column = 6, 8 do
      move_to(1, column)
      vim.wait(2 * delay)
    end
  end)
  helpers.equal(1, #shown)
  assert(shown[1]:find("broken query", 1, true))
  helpers.equal(1, asked)
end

tests["the jumps go from place to place without waiting"] = function()
  open_total()
  api.nvim_win_set_cursor(0, { 1, 8 })
  vim.cmd("clearjumps")
  local shown = editor.with_messages(function()
    press("]]")
    helpers.equal({ 2, 0 }, api.nvim_win_get_cursor(0))
    press("]]")
    helpers.equal({ 3, 7 }, api.nvim_win_get_cursor(0))
    press("]]")
    helpers.equal({ 3, 7 }, api.nvim_win_get_cursor(0))
    press("[[[[")
    helpers.equal({ 1, 6 }, api.nvim_win_get_cursor(0))
    press("[[")
  end)
  helpers.equal({ "This is the last reference", "This is the first reference" }, shown)
  helpers.equal({ 1, 8 }, { vim.fn.getjumplist()[1][1].lnum, vim.fn.getjumplist()[1][1].col })
end

tests["the jumps do nothing outside the places"] = function()
  open_total()
  api.nvim_win_set_cursor(0, { 2, 8 })
  helpers.equal({}, editor.with_messages(function()
    press("]][[")
  end))
  helpers.equal({ 2, 8 }, api.nvim_win_get_cursor(0))
end

tests["the jumps open folds"] = function()
  open_total()
  vim.wo[0][0].foldmethod = "manual"
  vim.cmd("2,3fold")
  api.nvim_win_set_cursor(0, { 1, 6 })
  press("]]")
  helpers.equal(-1, vim.fn.foldclosed(2))
end

tests["the jumps of the file types give way"] = function()
  local buf = open_total()
  api.nvim_create_autocmd("FileType", {
    pattern = { "python", "help" },
    callback = function(args)
      vim.keymap.set("n", "]]", "G", { buffer = args.buf })
      vim.keymap.set("n", "[[", "gg", { buffer = args.buf })
    end,
  })
  for filetype, count in pairs({ python = 0, help = 2 }) do
    vim.bo[buf].filetype = filetype
    vim.wait(20)
    local own = vim.tbl_filter(function(map)
      return map.lhs == "]]" or map.lhs == "[["
    end, api.nvim_buf_get_keymap(buf, "n"))
    helpers.equal(count, #own)
  end
end

local function with_diff(run)
  vim.o.fillchars = "eob: "
  local old = open_total()
  local left = api.nvim_get_current_win()
  vim.cmd("vsplit")
  local buf = open_buffer(vim.list_extend({ "added" }, total_lines))
  answer_with({ place(1, 6, 11, true), place(2, 0, 5), place(3, 7, 12) })
  local right = api.nvim_get_current_win()
  require("diff.split").open(left, right)
  local ok, problem = xpcall(run, debug.traceback, right, buf, old)
  require("diff.split").close(right)
  vim.cmd("only")
  assert(ok, problem)
end

local function covered(win)
  local positions = {}
  for _, match in ipairs(vim.fn.getmatches(win)) do
    positions[match.group] = positions[match.group] or {}
    for index = 1, 9 do
      table.insert(positions[match.group], match["pos" .. index])
    end
  end
  return positions
end

tests["a window with a diff gets matches over its colors"] = function()
  with_diff(function(win, buf)
    move_to(2, 7)
    rest(buf)
    helpers.equal({ { 2, 7, 5 } }, covered(win).LspReferenceWrite)
    helpers.equal({ { 3, 1, 5 }, { 4, 8, 5 } }, covered(win).LspReferenceText)
    api.nvim_buf_set_text(buf, 1, 0, 1, 0, { "  " })
    api.nvim_exec_autocmds("TextChanged", {})
    helpers.equal({ { 2, 9, 5 } }, covered(win).LspReferenceWrite)
    move_to(1, 0)
    helpers.equal({}, covered(win))
  end)
end

tests["the matches leave together with their buffer"] = function()
  with_diff(function(win, buf, old)
    move_to(2, 7)
    rest(buf)
    vim.cmd("vsplit")
    vim.cmd.enew()
    api.nvim_win_set_buf(win, old)
    helpers.equal({}, covered(win))
    vim.cmd("close")
  end)
end

tests["the start of a line in a diff does not light up by itself"] = function()
  with_diff(function(_, buf)
    move_to(3, 0)
    stay_dark(buf)
    move_to(2, 7)
    rest(buf)
    move_to(3, 0)
    vim.wait(2 * delay)
    helpers.equal(3, #highlighted(buf))
  end)
end

local function open_script(lines)
  references.setup()
  answer_with(nil)
  local buf = open_buffer(lines)
  vim.cmd.colorscheme("plain_light")
  vim.cmd("syntax on")
  vim.bo[buf].syntax = "javascript"
  return buf
end

local function words_at(buf, row, column)
  return vim.tbl_map(function(found)
    return { found.row, found.column, found.end_column }
  end, require("ui.references.text").find(buf, row, column))
end

tests["equal words outside comments and strings are found without a parser"] = function()
  local buf = open_script({
    "let total = totals + 1 // total", "/* total */ print('total', total)", "Total(`${total}`)", "// @see total",
  })
  helpers.equal({ { 0, 4, 9 }, { 1, 27, 32 }, { 2, 9, 14 } }, words_at(buf, 0, 6))
end

tests["keywords, literals and blanks are not names"] = function()
  local buf = open_script({ "let total = 12", "let other = this.total ? null : true // other", "const one = 'let'" })
  for row, columns in ipairs({ { 0, 3, 10, 12 }, { 12, 25, 32, 41 }, { 0, 14 } }) do
    for _, column in ipairs(columns) do
      helpers.equal({}, words_at(buf, row - 1, column))
    end
  end
  helpers.equal({ { 1, 4, 9 } }, words_at(buf, 1, 4))
end

tests["the word before the cursor counts while typing"] = function()
  open_total()
  local cursor = require("ui.references.places").cursor
  _G.typed_at = {}
  _G.note_cursor = function()
    table.insert(_G.typed_at, { cursor() })
  end
  press("2G05li<Cmd>lua note_cursor()<CR><Esc>")
  press("2G03li<Cmd>lua note_cursor()<CR><Esc>")
  press("Aż<Cmd>lua note_cursor()<CR><Esc>")
  helpers.equal({ { 1, 4 }, { 1, 3 }, { 1, 12 } }, _G.typed_at)
  api.nvim_win_set_cursor(0, { 2, 5 })
  helpers.equal({ 1, 5 }, { cursor() })
end

return tests
