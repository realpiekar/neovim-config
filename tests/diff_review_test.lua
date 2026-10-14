local bar = require("diff.review.bar")
local helpers = require("helpers")
local jump = require("diff.review.jump")
local position = require("diff.review.position")
local regions = require("diff.review.regions")
local ribbons = require("diff.review.ribbons")
local tests = {}

local function moved_block(base_path, base_lnum, target_path, target_lnum, count)
  return {
    base = { path = base_path, lnum = base_lnum, count = count },
    target = { path = target_path, lnum = target_lnum, count = count },
  }
end

local function bar_groups(file, height)
  file = vim.tbl_extend("keep", file, {
    side = "target", hunks = {}, moved_away = {}, moved_blocks = {},
    total = height, top = 1, bottom = file.total or height,
  })
  return vim.iter(bar.rows(file, height)):flatten():totable()
end

tests["a diff is read into regions with both sides"] = function()
  local parsed = regions.parse(table.concat({
    "diff --git a/old.lua b/new.lua", "--- a/old.lua", "+++ b/new.lua",
    "@@ -3,2 +4,3 @@ function name()", " same", "-gone", "+--- a/not_a_header", "+added",
    "@@ -20 +30 @@", "-one", "\\ No newline at end of file", "+two",
    "diff --git a/fresh.lua b/fresh.lua", "--- /dev/null", "+++ b/fresh.lua", "@@ -0,0 +1 @@", "+first", "",
  }, "\n"))
  helpers.equal({
    {
      old_path = "old.lua", new_path = "new.lua", old_start = 3, new_start = 4,
      old = { "same", "gone" }, new = { "same", "--- a/not_a_header", "added" },
    },
    { old_path = "old.lua", new_path = "new.lua", old_start = 20, new_start = 30, old = { "one" }, new = { "two" } },
    { new_path = "fresh.lua", old_start = 0, new_start = 1, old = {}, new = { "first" } },
  }, parsed)
end

tests["quoted and spaced names in a diff are decoded"] = function()
  local parsed = regions.parse(table.concat({
    'diff --git "a/tab\\there" "b/\\305\\274 \\"x\\""', '--- "a/tab\\there"', '+++ "b/\\305\\274 \\"x\\""',
    "@@ -1 +1 @@", "-a", "+b",
    "diff --git a/two words b/two words", "--- a/two words\t", "+++ b/two words\t", "@@ -1 +1 @@", "-a", "+b",
  }, "\n"))
  helpers.equal("tab\there", parsed[1].old_path)
  helpers.equal('ż "x"', parsed[1].new_path)
  helpers.equal("two words", parsed[2].old_path)
end

tests["the paired line follows the last pair above the cursor"] = function()
  local block = moved_block("a", 10, "b", 40, 6)
  block.pairs = { { 10, 41 }, { 12, 43 }, { 15, 45 } }
  helpers.equal(43, jump.paired_line(block, "base", 13))
  helpers.equal(12, jump.paired_line(block, "target", 44))
  helpers.equal(10, jump.paired_line(block, "target", 40))
end

tests["the position shows the count until the first change"] = function()
  helpers.equal({ "", "1 change", "4 changes", "2/4" }, {
    position.label(0, 0), position.label(0, 1), position.label(0, 4), position.label(2, 4),
  })
end

tests["ribbons join changes and moved blocks of the shown file"] = function()
  local spans = ribbons.spans(
    { { 2, 1, 2, 1 }, { 5, 0, 6, 2 }, { 9, 1, 11, 1, "spacing" }, { 20, 3, 21, 0 } },
    { moved_block("a", 20, "b", 1, 3), moved_block("x", 1, "y", 1, 3), moved_block("a", 30, "a", 40, 2) },
    { path = "a" }
  )
  helpers.equal({
    { base = { first = 2, last = 2 }, target = { first = 2, last = 2 }, group = "ReviewChange" },
    { base = { first = 6, last = 5 }, target = { first = 6, last = 7 }, group = "ReviewPlusEmph" },
    { base = { first = 20, last = 22 }, group = "ReviewRibbon2" },
    { base = { first = 30, last = 31 }, target = { first = 40, last = 41 }, group = "ReviewRibbon1" },
  }, spans)
end

tests["a level ribbon fills whole rows and leaves the separator elsewhere"] = function()
  local empty = { "WinSeparator", "", "", "", "", "", "" }
  local full = { "Band", "Band", "Band", "Band", "Band", "Band", "Band" }
  helpers.equal({ empty, full, full, empty }, ribbons.rows({ { from = { 1, 3 }, to = { 1, 3 }, group = "Band" } }, 4))
end

tests["a ribbon with one end narrows to a single row"] = function()
  local rows = ribbons.rows({ { from = { 0, 4 }, group = "Band" } }, 4)
  helpers.equal({ 4, 1 }, vim.tbl_map(function(column)
    return #vim.tbl_filter(function(row)
      return row[column] == "Band"
    end, rows)
  end, { 1, 7 }))
end

tests["the bar marks added, removed and changed lines"] = function()
  helpers.equal({ "ReviewBarAdd", "", "ReviewBarChange", "", "ReviewBarDelete", "" }, bar_groups({
    hunks = { { 0, 0, 1, 1 }, { 2, 1, 3, 1 }, { 4, 2, 4, 0 } },
  }, 6))
end

tests["the bar does not mark lines that only moved away as removed"] = function()
  helpers.equal({ "", "ReviewBarMoved", "ReviewBarMoved", "" }, bar_groups({
    hunks = { { 7, 2, 0, 0 } }, moved_away = { [7] = true, [8] = true },
    moved_blocks = { moved_block("a", 7, "a", 2, 2) },
  }, 4))
end

tests["the bar scales a long file and shows the visible part"] = function()
  helpers.equal({ "ReviewBarChange", "ReviewBarThumb", "ReviewBarThumb", "", "" }, bar_groups({
    hunks = { { 0, 0, 1, 2 }, { 5, 1, 7, 0 } }, total = 50, top = 11, bottom = 30,
  }, 5))
end

return tests
