local file_change = require("diff.panel.file_change")
local help = require("diff.panel.help")
local helpers = require("helpers")
local tree = require("diff.panel.tree")
local tests = {}

local function changed(path, fields)
  return vim.tbl_extend("force", {
    path = path, status = " M", old_mode = "100644", mode = "100644", old_oid = "1", oid = "2", added = 1, removed = 0,
  }, fields or {})
end

tests["the tree nests files and joins folders with one child"] = function()
  local content = tree.build({ entries = {
    changed("lua/diff/panel/keys.lua"), changed("lua/diff/panel/list.lua"),
    changed("lua/git/log.lua"), changed("README.md"),
  } })
  helpers.equal({
    "Diff: working tree",
    "lua/",
    "├╴diff/panel/",
    "│ ├╴keys.lua",
    "│ └╴list.lua",
    "└╴git/",
    "  └╴log.lua",
    "README.md",
    "",
    "g? help  <CR> open/fold  q close",
  }, content.lines)
  helpers.equal({ "0", ">1", ">2", "2", "2", ">2", "2", "0", "0", "0" }, content.folds)
  helpers.equal({ 4, 5, 7, 8 }, content.file_lnums)
end

tests["a folder knows its files and the sum of their changes"] = function()
  local content = tree.build({ entries = {
    changed("lua/a.lua", { added = 2, removed = 1 }),
    changed("lua/b.lua", { added = 3, removed = 4 }),
    changed("z.lua"),
  } })
  local folder = content.nodes["lua/"]
  helpers.equal({ 1, 2, 5, 5, false }, { folder.first, folder.last, folder.added, folder.removed, folder.binary })
  local image = changed("img/logo.png")
  image.added, image.removed = nil, nil
  helpers.equal(true, tree.build({ entries = { image } }).nodes["img/"].binary)
end

tests["a renamed file shows the old name, and the old path after a move"] = function()
  local content = tree.build({ entries = {
    changed("src/new.lua", { oldpath = "src/old.lua" }),
    changed("src/moved.lua", { oldpath = "lib/moved.lua" }),
  } })
  helpers.equal({ "├╴old.lua → new.lua", "└╴lib/moved.lua → moved.lua" }, vim.list_slice(content.lines, 3, 4))
end

tests["the header names the commit or the compared revision"] = function()
  local commit = tree.build({ entries = {}, commit = { "abc1234 Add a panel", "Author: Ann" } })
  helpers.equal({ "abc1234", "Add a panel", "No changes" }, vim.list_slice(commit.lines, 1, 3))
  helpers.equal(2, commit.header_lines)
  local compared = tree.build({ entries = {}, revision = ("0123456789"):rep(4) .. "..main" })
  helpers.equal("Diff: 01234567..main", compared.lines[1])
end

tests["the kind comes from Git for commits and from both sides for the working tree"] = function()
  helpers.equal("C", file_change.kind(changed("a", { status = "C" }), true))
  helpers.equal("M", file_change.kind(changed("a", { status = "T" }), true))
  helpers.equal("?", file_change.kind(changed("a", { status = "??" }), false))
  helpers.equal("R", file_change.kind(changed("a", { oldpath = "b" }), false))
  helpers.equal("A", file_change.kind(changed("a", { old_mode = "000000" }), false))
  helpers.equal("D", file_change.kind(changed("a", { mode = "000000" }), false))
  helpers.equal("M", file_change.kind(changed("a"), false))
end

tests["a new edit keeps the shown sides, another base does not"] = function()
  helpers.equal(true, file_change.same_sides(changed("a"), changed("a", { oid = "3", added = 9 })))
  helpers.equal(true, file_change.same_sides(changed("a"), changed("a", { mode = "100755" })))
  helpers.equal(false, file_change.same_sides(changed("a"), changed("a", { old_oid = "3" })))
  helpers.equal(false, file_change.same_sides(changed("a"), changed("a", { mode = "120000" })))
end

tests["the help joins keys that do the same"] = function()
  local lines = help.lines({ { "<S-CR>", "Open file" }, { "zc", "Fold directory" }, { "zC", "Fold directory" } })
  helpers.equal({ "Shift+Enter        Open file", "zc zC              Fold directory", "" }, vim.list_slice(lines, 1, 3))
end

return tests
