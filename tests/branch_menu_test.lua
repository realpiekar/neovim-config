local branch_menu = require("git.branch_menu")
local editor = require("editor")
local helpers = require("helpers")
local popup = require("popup")
local popup_queue = require("popup.queue")
local equal, git, press = helpers.equal, helpers.git, helpers.press
local tests = {}

local git_window = { open = function() end, toggle = function() end, open_review = function() end }

local function repo_with_topic()
  local repo = helpers.empty_repo()
  helpers.write(repo .. "/notes.txt", { "first" })
  helpers.commit(repo, "First")
  git(repo, "switch", "--quiet", "--create", "topic")
  helpers.write(repo .. "/notes.txt", { "topic" })
  helpers.commit(repo, "Topic")
  git(repo, "switch", "--quiet", "main")
  helpers.write(repo .. "/notes.txt", { "main" })
  helpers.commit(repo, "Main")
  return repo
end

local function wait_until(what, condition)
  assert(vim.wait(60000, condition, 10), "timed out: " .. what)
end

local function captured(kind, begin)
  local original, seen = popup[kind], nil
  popup[kind] = function(...)
    seen = { ... }
  end
  local ok, problem = pcall(begin)
  local opened = ok and vim.wait(60000, function()
    return seen ~= nil
  end, 5)
  popup[kind] = original
  assert(ok, problem)
  assert(opened, "no " .. kind .. " was opened")
  return seen[1]
end

local function item_in(items, label)
  return assert(vim.iter(items):find(function(item)
    return item.label == label
  end), "no " .. label)
end

local function menu_of(repo)
  return captured("menu", function()
    branch_menu.open(repo, git_window)
  end)
end

local function actions_of(repo, branch)
  return captured("menu", item_in(menu_of(repo), branch).action)
end

local function popup_text()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= "" then
      return table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "\n")
    end
  end
  return ""
end

local function wait_for_popup(text)
  wait_until("popup with " .. text, function()
    return popup_text():find(text, 1, true) ~= nil
  end)
end

tests["the menu lists the current branch, other local ones, then remote ones"] = function()
  local repo = repo_with_topic()
  git(repo, "update-ref", "refs/remotes/origin/main", "main")
  local rows = vim.tbl_map(function(item)
    return item == "-" and item or (item.chosen and "* " or "") .. item.label
  end, menu_of(repo))
  equal({ "-", "* main", "topic", "-", "origin/main", "-", "Find Branch…", "New Branch…", "Open Git Tree" }, rows)
end

tests["a branch has the actions of the Git window"] = function()
  local items = actions_of(repo_with_topic(), "topic")
  for _, label in ipairs({
    "Checkout", "New Branch from 'topic'…", "Compare with 'main'", "Merge 'topic' into 'main'", "Rebase 'main' onto 'topic'",
    "Rename…", "Delete",
  }) do
    equal(true, item_in(items, label).enabled)
  end
  equal(false, item_in(items, "Update").enabled)
  equal(false, item_in(items, "Push…").enabled)
end

tests["the real menus check out the chosen branch without a Git window"] = function()
  local repo, tabs, closed = repo_with_topic(), #vim.api.nvim_list_tabpages(), 0
  local on_all_closed = popup_queue.on_all_closed
  popup_queue.on_all_closed = function()
    closed = closed + 1
  end
  local closed_between
  local messages = editor.with_messages(function(shown)
    branch_menu.open(repo, git_window)
    wait_for_popup("Open Git Tree")
    press("jj<CR>")
    wait_for_popup("Rename…")
    closed_between = closed
    press("c")
    wait_until("checkout", function()
      return #shown > 0
    end)
  end)
  popup_queue.on_all_closed = on_all_closed
  equal({ "Now on topic" }, messages)
  equal("topic", git(repo, "branch", "--show-current"))
  equal({ 0, 1, "" }, { closed_between, closed, popup_text() })
  equal(tabs, #vim.api.nvim_list_tabpages())
end

tests["deleting a branch warns about its commits and can be undone"] = function()
  local repo = repo_with_topic()
  local hash = git(repo, "rev-parse", "topic")
  local question = captured("dialog", item_in(actions_of(repo, "topic"), "Delete").action)
  equal("Delete topic and lose this work?", question.title)
  assert(question.text[2]:find("Topic", 1, true))
  local answer = captured("dialog", question.buttons[2].action)
  equal("Deleted topic, it was at " .. hash:sub(1, 8), answer.title)
  equal("main", git(repo, "branch", "--format=%(refname:short)"))
  local messages = editor.with_messages(function(shown)
    answer.buttons[2].action()
    wait_until("restored branch", function()
      return #shown > 0
    end)
  end)
  equal({ "Restored topic" }, messages)
  equal(hash, git(repo, "for-each-ref", "--format=%(objectname)", "refs/heads/topic"))
end

tests["an unfinished merge can be aborted from the menu"] = function()
  local repo = repo_with_topic()
  assert(not pcall(git, repo, "merge", "topic"))
  local items = menu_of(repo)
  equal({ "Open Conflicts", "Continue", "Abort" }, vim.tbl_map(function(item)
    return item.label
  end, vim.list_slice(items, 1, 3)))
  equal(false, item_in(items, "New Branch…").enabled)
  local messages = editor.with_messages(function(shown)
    item_in(items, "Abort").action()
    wait_until("aborted merge", function()
      return #shown > 0
    end)
  end)
  equal({ "Aborted the merge" }, messages)
  equal(nil, vim.uv.fs_stat(repo .. "/.git/MERGE_HEAD"))
end

tests["the session has every method that branch actions and flows call"] = function()
  local tests_folder = vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2)))
  local git_folder = vim.fs.dirname(tests_folder) .. "/lua/git/"
  local session = helpers.await(function(done)
    require("git.repo").open(repo_with_topic(), function(repo)
      require("git.branch_menu.session").load(repo, git_window, done)
    end)
  end)
  local missing = {}
  for _, name in ipairs({
    "actions/branch", "actions/operation", "actions/repository", "flows/merging", "flows/names", "flows/references",
    "flows/remote", "flows/runner", "flows/worktrees", "host/init", "host/conflicts", "host/worktree_tabs",
  }) do
    local source = table.concat(vim.fn.readfile(git_folder .. name .. ".lua"), "\n")
    for _, object in ipairs({ "window", "host" }) do
      for method in source:gmatch("%f[%w]" .. object .. ":([%w_]+)%(") do
        if type(session[method]) ~= "function" then
          missing[#missing + 1] = name .. " " .. method
        end
      end
    end
  end
  equal({}, missing)
end

return tests
