local actions = require("git.actions")
local description = require("git.filters.description")
local equal = require("helpers").equal
local flows = require("git.flows")
local menus = require("git.actions.menus")
local query = require("git.filters.query")
local popup = require("popup")
local tests = {}

local hash = ("1"):rep(40)
local other_hash = ("2"):rep(40)

local function capture(kind, open)
  local original, captured = popup[kind], {}
  popup[kind] = function(...)
    captured[#captured + 1] = { ... }
  end
  local ok, problem = pcall(open)
  popup[kind] = original
  assert(ok, problem)
  return captured
end

local function fake_window(here)
  local said, calls = {}, {}
  return {
    said = said, calls = calls, running = {}, filter = {}, worktrees = {},
    refs = {
      head = { branch = "main", hash = hash }, main = "main",
      locals = { { name = "main" } }, remotes = {}, tags = {}, remote_names = {},
    },
    here = function()
      return here or {}
    end,
    begin = function() end,
    finish = function()
      return true
    end,
    refresh = function() end,
    say = function(_, text)
      said[#said + 1] = text
    end,
    repo = {
      losses = function(_, _, _, answer)
        answer({ "1 commit only here:", "  one" })
      end,
      delete_branch = function(_, args, answer)
        calls[#calls + 1] = vim.deepcopy(args)
        if #calls == 1 then
          answer(nil, "Something is lost", "losses", { "2 commits only here:", "  one", "  two" })
        else
          answer({ hash = other_hash })
        end
      end,
    },
  }
end

local function menu_of(window, target)
  return capture("menu", function()
    actions.menu(window, target, "cursor")
  end)[1][1]
end

local function item_in(items, label)
  return vim.iter(items):find(function(item)
    return item.label == label
  end)
end

tests["every menu names known actions"] = function()
  local kinds = { "repository", "branch", "remote", "tag", "commit", "commits", "worktree", "changes", "stash", "file", "path" }
  for _, kind in ipairs(kinds) do
    for _, id in ipairs(menus.for_target({ kind = kind })) do
      assert(id == "-" or actions.actions[id], kind .. " has no action " .. id)
    end
  end
  equal({ "fetch" }, menus.for_target({ kind = "section", section = "remote" }))
  equal(menus.for_target({ kind = "repository" }), menus.for_target({ kind = "folder" }))
end

tests["labels name the branches they work on"] = function()
  local target = { kind = "branch", item = { name = "feature/{current}", hash = other_hash, ref = "refs/heads/feature" } }
  equal("Merge 'feature/{current}' into 'main'", actions.label("merge", fake_window(), target))
  equal("Rebase 'main' onto 'feature/{current}'", actions.label("rebase", fake_window(), target))
end

tests["a menu hides actions that make no sense and disables the ones that cannot run"] = function()
  local current = menu_of(fake_window(), { kind = "branch", item = { name = "main", hash = hash } })
  equal(nil, item_in(current, "Merge 'main' into 'main'"))
  equal(false, item_in(current, "Checkout").enabled)
  local target = { kind = "branch", item = { name = "topic", hash = other_hash } }
  equal(true, item_in(menu_of(fake_window(), target), "Checkout").enabled)
  equal(false, item_in(menu_of(fake_window({ operation = "merge" }), target), "Checkout").enabled)
end

tests["losing work needs a new confirmation when the losses change"] = function()
  local window = fake_window()
  local first = capture("dialog", function()
    flows.delete_branch(window, { name = "topic", hash = other_hash })
  end)[1][1]
  equal("Delete topic and lose this work?", first.title)
  equal({ "1 commit only here:", "  one" }, first.text)
  equal({ label = "Cancel" }, first.buttons[1])
  equal(true, first.buttons[2].danger)
  equal({}, window.calls)
  local second = capture("dialog", first.buttons[2].action)[1][1]
  equal("Something changed since you were asked. This is how it is now:", second.text[1])
  equal({}, window.said)
  second.buttons[2].action()
  equal({ "2 commits only here:", "  one", "  two" }, window.calls[2].accepted)
  equal({ "Deleted topic, it was at 22222222" }, window.said)
end

tests["filter chips describe the active filters"] = function()
  local filter = { branch = { name = "main" }, date = { label = "Last 7 days" } }
  local texts = vim.tbl_map(function(chunk)
    return chunk[1]
  end, description.chips(filter))
  equal(" Text or hash ▾   Branch: main ×   User ▾   Date: Last 7 days ×   Path ▾  ", table.concat(texts))
  equal(" Filter: 2 ▾ ", description.short_chips(filter)[1][1])
  equal(1, #description.short_chips({}))
end

tests["days are checked and read"] = function()
  equal(nil, query.days_problem("2026-1-3 2026-02-15"))
  equal("2026-02-31 is not a day like 2026-01-31", query.days_problem("2026-01-31 2026-02-31"))
  equal("Write one day or two: 2026-01-31 2026-02-15", query.days_problem("one two three"))
  equal({ label = "2026-01-31", since = "2026-01-31", until_ = "2026-01-31" }, query.days("2026-01-31"))
  equal({ label = "2026-01-31 to 2026-02-15", since = "2026-01-31", until_ = "2026-02-15" }, query.days("2026-01-31 - 2026-02-15"))
end

tests["the most active authors come first"] = function()
  local commits = vim.tbl_map(function(author)
    return { author = author }
  end, { "Zed", "Ann", "Bob", "Zed" })
  equal({ "Zed", "Ann", "Bob" }, query.authors(commits))
end

tests["a local branch wins over a remote one with the same name"] = function()
  local names, by_name = query.branches({
    locals = { { name = "main", ref = "local" } }, remotes = { { name = "main", ref = "remote" } },
  })
  equal({ "main", "main" }, names)
  equal("local", by_name.main.ref)
end

return tests
