local editor = require("editor")
local helpers = require("helpers")
local samples = require("replace_samples")
local structure = require("replace.search.structure")
local with_values = require("replacing").with_values

local api = vim.api
local tests = {}

local function texts_after(folder, query, replacement, options)
  local plan, result = samples.plan(folder, query, replacement, options)
  local texts = {}
  for _, file in ipairs(plan.files) do
    texts[file.path] = file:text_of("after")
  end
  return texts, result.left_out
end

tests["plain text is replaced as it is typed"] = function()
  local folder = samples.project({ ["a.txt"] = "cena: 5$ (50%) C:\\dir & a/b\nżółw i żółć\n" })
  helpers.equal({ ["a.txt"] = "cena: $1\\0&%n/ & a/b\nżółw i żółć\n" }, texts_after(folder, "5$ (50%) C:\\dir", "$1\\0&%n/"))
  helpers.equal({ ["a.txt"] = "cena: 5$ (50%) C:\\dir & a/b\nlis i żółć\n" }, texts_after(folder, "żółw", "lis"))
  helpers.equal({ ["a.txt"] = "cena: 5$ (50%) C:\\dir & a/b i żółć\n" }, texts_after(folder, "↵żółw", ""))
end

tests["case, whole words, the filter and the scope work as in the search"] = function()
  local folder = samples.project({
    ["a.js"] = "name Name names", ["b.lua"] = "name", ["src/c.js"] = "name", [".git/config"] = "name", ["debug.log"] = "name",
    [".ignore"] = "*.log\n",
  })
  helpers.equal({ ["a.js"] = "x x xs", ["b.lua"] = "x", ["src/c.js"] = "x" }, texts_after(folder, "name", "x"))
  helpers.equal({ ["a.js"] = "x Name names" }, texts_after(folder, "name", "x", { case = true, word = true, filter = "a.js" }))
  helpers.equal({ ["src/c.js"] = "x" }, texts_after(folder, "name", "x", { scope = { folder = folder .. "/src" } }))
  helpers.equal({ ["b.lua"] = "x" }, texts_after(folder, "name", "x", {
    scope = { only = { "b.lua", "a.js" }, ignored = true }, filter = "!js",
  }))
end

local function ripgrep_fills_groups()
  return vim.version.ge(vim.system({ "rg", "--version" }):wait().stdout:match("%d+%.%d+%.%d+"), "15.0.0")
end

tests["a regular expression finds what the search shows and may put line breaks and tabs into the replacement"] = function()
  local folder = samples.project({ ["a.txt"] = "first(one, two)\r\nfirst(3, 4)\r\n" })
  local options = { regex = true }
  helpers.equal({ ["a.txt"] = "first(\n\tx, two)\nfirst(3, 4)\n" }, texts_after(folder, "on\\w", "\\n\\tx", options))
  helpers.equal({}, texts_after(folder, "\\)$", ");", options))
  local _, problem = pcall(samples.plan, folder, "(", "x", options)
  assert(problem:find("Not a valid regular expression: unclosed group", 1, true), problem)
end

tests["groups of a regular expression go into the replacement, or the message asks for a newer ripgrep"] = function()
  local folder = samples.project({ ["a.txt"] = "first(one, two)\nfirst(3, 4)\n" })
  local options = { regex = true }
  if ripgrep_fills_groups() then
    helpers.equal({ ["a.txt"] = "first(two, one)\nfirst(4, 3)\n" }, texts_after(folder, "\\((\\w+), (\\w+)\\)", "($2, $1)", options))
    helpers.equal({ ["a.txt"] = "first(\n\tone, $)\nfirst(3, 4)\n" }, texts_after(folder, "(one), two", "\\n\\t$1, $$", options))
  else
    local _, problem = pcall(samples.plan, folder, "(one)", "$1", options)
    assert(problem:find("need ripgrep 15 or newer", 1, true), problem)
  end
end

tests["an open buffer is searched as it is now, but only when the search shows its file"] = function()
  local folder = samples.project({ ["a.txt"] = "old\n", ["b.txt"] = "nothing\n" })
  for _, name in ipairs({ "a.txt", "b.txt" }) do
    vim.cmd.edit(folder .. "/" .. name)
    api.nvim_buf_set_lines(0, 0, 0, false, { "mine old" })
  end
  helpers.equal({ ["a.txt"] = "mine new\nnew\n" }, texts_after(folder, "old", "new"))
  editor.close_everything()
end

tests["files that are left out are named with the reason"] = function()
  local folder = samples.project({
    ["big.txt"] = "old\n" .. ("line\n"):rep(400000), ["binary.txt"] = "old" .. (" "):rep(70000) .. "\0", ["latin.txt"] = "\233 old",
    ["linked.txt"] = "old", ["locked.txt"] = "old", ["ok.txt"] = "old",
  })
  assert(vim.uv.fs_link(folder .. "/linked.txt", vim.fn.tempname()))
  vim.uv.fs_chmod(folder .. "/locked.txt", tonumber("444", 8))
  local texts, left_out = texts_after(folder, "old", "żółw")
  helpers.equal({ ["ok.txt"] = "żółw" }, texts)
  local reasons = {}
  for _, item in ipairs(left_out) do
    reasons[item.path] = item.reason
  end
  helpers.equal({ "too big", "not UTF-8", "has hard links", "read-only" }, {
    reasons["big.txt"], reasons["latin.txt"], reasons["linked.txt"], reasons["locked.txt"],
  })
end

tests["a replacement equal to the text is not a change"] = function()
  local folder = samples.project({ ["a.txt"] = "same\n" })
  helpers.equal({}, texts_after(folder, "same", "same"))
end

local function with_fake_ast_grep(matches, action)
  local bin = vim.fn.tempname()
  helpers.write(bin .. "/matches", vim.tbl_map(vim.json.encode, matches))
  helpers.write(bin .. "/ast-grep", {
    "#!/bin/sh", 'printf "%s\\n" "$@" > ' .. bin .. "/arguments", "cat " .. bin .. "/matches",
  })
  vim.fn.setfperm(bin .. "/ast-grep", "rwxr-xr-x")
  with_values(vim.env, { PATH = bin .. ":" .. vim.env.PATH }, action)
  return vim.fn.readfile(bin .. "/arguments")
end

tests["the structural search asks ast-grep about the files of the scope"] = function()
  local folder = samples.project({ ["a.js"] = "foo(1, 2)", ["b.lua"] = "foo(1, 2)" })
  local arguments = with_fake_ast_grep({
    { file = "a.js", text = "foo(1, 2)", replacement = "foo(2, 1)", range = { byteOffset = { start = 0, ["end"] = 9 } },
      metaVariables = { single = {} } },
    { file = "b.lua", text = "foo(1, 2)", replacement = "foo(, )", range = { byteOffset = { start = 0, ["end"] = 9 } } },
  }, function()
    helpers.equal({ ["a.js"] = "foo(2, 1)" }, texts_after(folder, "foo($A, $B)", "foo($B, $A)", { is_structural = true, filter = "js" }))
  end)
  helpers.equal({
    "run", "--pattern", "foo($A, $B)", "--rewrite", "foo($B, $A)", "--json=stream", "--", "./a.js",
  }, arguments)
end

tests["a variable that the pattern does not have is reported"] = function()
  helpers.equal("$C is not in the pattern", structure.problem_in("foo($A, $$$REST)", "foo($C, $$$REST, $A)"))
  helpers.equal(nil, structure.problem_in("foo($A, $$$REST)", "foo($$$REST, $A)"))
end

return tests
