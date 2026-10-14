local api = vim.api
local helpers = require("helpers")
local hunk_list = require("diff.hunks")
local line_map = require("diff.split.line_map")
local transfer = require("diff.split.transfer")
local tests = {}

local added_on_top = { 0, 0, 1, 10 }
local changed_shorter = { 5, 4, 15, 2 }
local removed = { 20, 3, 27, 0 }
local hunks = { added_on_top, changed_shorter, removed }

tests["neighbouring hunks become one group"] = function()
  local taken, given, far = { 2, 1, 1, 0 }, { 2, 0, 2, 1 }, { 9, 1, 9, 1 }
  local groups = hunk_list.merge({ taken, given, far })
  helpers.equal(2, #groups)
  helpers.equal({ 2, 1, 2, 1, hunks = { taken, given } }, groups[1])
  helpers.equal({ 9, 1, 9, 1, hunks = { far } }, groups[2])
end

tests["a group without own lines keeps the line above it"] = function()
  helpers.equal({ 0, 0, 1, 10, hunks = { added_on_top } }, hunk_list.merge({ added_on_top })[1])
  helpers.equal({ 1, 0, 1, 10 }, hunk_list.region(added_on_top))
end

tests["the next line is found with a direction and a count"] = function()
  local lines = { 3, 8, 20 }
  helpers.equal(8, hunk_list.next_line(lines, 3, true, 1))
  helpers.equal(20, hunk_list.next_line(lines, 3, true, 9))
  helpers.equal(3, hunk_list.next_line(lines, 8, false, 1))
  helpers.equal(3, hunk_list.next_line(lines, 40, false, 3))
  helpers.equal(nil, hunk_list.next_line(lines, 20, true, 1))
  helpers.equal(nil, hunk_list.next_line({}, 1, true, 1))
end

tests["a line is found on the other side"] = function()
  helpers.equal(14, line_map.opposite(hunks, 1, 4))
  helpers.equal(16, line_map.opposite(hunks, 1, 7))
  helpers.equal(26, line_map.opposite(hunks, 1, 18))
  helpers.equal(1, line_map.opposite(hunks, 2, 10))
  helpers.equal(31, line_map.opposite(hunks, 2, 36))
  helpers.equal(23, line_map.opposite(hunks, 2, 28))
  helpers.equal(20, line_map.opposite(hunks, 2, 28, true))
end

tests["aligned sides show the same text in the same row"] = function()
  for old = 1, 40 do
    helpers.equal(old, line_map.line_at(hunks, 1, line_map.row_of(hunks, 1, old)))
  end
  for old, new in pairs({ [1] = 11, [4] = 14, [9] = 17, [23] = 28, [40] = 45 }) do
    helpers.equal(line_map.row_of(hunks, 1, old), line_map.row_of(hunks, 2, new))
  end
end

tests["only the selected part of a change is carried over"] = function()
  helpers.equal({ { 6, 2, 16, 1 } }, transfer.parts_between(hunks, 1, 6, 7, 50))
  helpers.equal({ { 8, 1, 17, 0 } }, transfer.parts_between(hunks, 1, 8, 12, 50))
  helpers.equal({ { 1, 0, 1, 10 } }, transfer.parts_between(hunks, 1, 1, 1, 50))
  helpers.equal({}, transfer.parts_between(hunks, 1, 10, 15, 50))
end

tests["the change under the cursor includes the line below a removal"] = function()
  local groups = vim.tbl_map(hunk_list.region, hunks)
  helpers.equal(groups[2], transfer.group_at(groups, 1, 6, 50))
  helpers.equal(groups[2], transfer.group_at(groups, 1, 9, 50))
  helpers.equal(groups[3], transfer.group_at(groups, 2, 28, 50))
  helpers.equal(nil, transfer.group_at(groups, 1, 15, 50))
end

tests["unchanged lines between distant changes are folded together"] = function()
  local groups = { { 20, 1, 20, 3 }, { 30, 1, 32, 1 }, { 60, 2, 62, 0 } }
  helpers.equal({ { 1, 1 }, { 37, 39 }, { 68, 68 } }, require("diff.split.folds").unchanged_starts(groups, 90))
end

local function numbered(first, last)
  local lines = {}
  for number = first, last do
    lines[#lines + 1] = "value " .. number
  end
  return lines
end

local function with_split(old, new, run)
  vim.o.columns, vim.o.lines, vim.o.fillchars = 120, 40, "eob: "
  vim.cmd("tabnew")
  local buffers = {}
  for side, lines in ipairs({ old, new }) do
    buffers[side] = api.nvim_create_buf(false, true)
    api.nvim_buf_set_lines(buffers[side], 0, -1, false, lines)
  end
  local right = api.nvim_get_current_win()
  api.nvim_win_set_buf(right, buffers[2])
  local left = api.nvim_open_win(buffers[1], false, { split = "left", win = right })
  local split = require("diff.split")
  split.open(left, right)
  local ok, problem = xpcall(run, debug.traceback, split, left, right)
  split.close(right)
  vim.cmd("tabclose!")
  for _, buf in ipairs(buffers) do
    api.nvim_buf_delete(buf, { force = true })
  end
  assert(ok, problem)
end

tests["obtaining every line makes both sides equal"] = function()
  local old = numbered(1, 60)
  local new = vim.list_extend({ "top" }, numbered(4, 58))
  new[20] = "changed"
  with_split(old, new, function(split, _, right)
    split.obtain(1, #new)
    helpers.equal(old, api.nvim_buf_get_lines(api.nvim_win_get_buf(right), 0, -1, false))
    helpers.equal({}, split.view().groups)
  end)
end

tests["putting carries over the change under the cursor"] = function()
  local old, new = numbered(1, 60), numbered(1, 60)
  new[10], new[40] = "changed", "changed too"
  with_split(old, new, function(split, left)
    assert(split.next_change(true) and split.next_change(true))
    helpers.equal(40, vim.fn.line("."))
    split.put()
    old[40] = "changed too"
    helpers.equal(old, api.nvim_buf_get_lines(api.nvim_win_get_buf(left), 0, -1, false))
    helpers.equal(false, split.next_change(true))
  end)
end

tests["both sides scroll to the same text"] = function()
  local old = numbered(1, 300)
  local new = vim.list_extend(numbered(1001, 1010), numbered(1, 300))
  with_split(old, new, function(split, left)
    vim.cmd("windo normal! zR")
    vim.cmd("normal! 200Gzt")
    split.sync()
    helpers.equal({ 200, 190 }, { vim.fn.line("w0"), vim.fn.line("w0", left) })
    helpers.equal(190, vim.fn.line(".", left))
  end)
end

tests["both sides scroll together right after an undo shortens the file"] = function()
  with_split(numbered(1, 300), numbered(1, 300), function(split, _, right)
    vim.cmd("windo normal! zR")
    api.nvim_buf_set_lines(api.nvim_win_get_buf(right), -1, -1, false, numbered(301, 600))
    vim.cmd("normal! G")
    split.sync()
    vim.cmd("silent undo")
    split.sync()
    helpers.equal(300, vim.fn.line("$"))
  end)
end

return tests
