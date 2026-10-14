local actions = require("git.actions")
local helpers = require("helpers")
local shown = require("git.window.shown")
local time_slices = require("time_slices")
local tests = {}
local equal = helpers.equal

package.loaded["nvim-web-devicons"] = package.loaded["nvim-web-devicons"] or {
  get_icon = function()
    return "i", "Icon"
  end,
}

local function wait_for(condition)
  assert(vim.wait(60000, condition, 10), "timed out")
end

local function hold(repo, method)
  local ask, give = repo[method], nil
  repo[method] = function(self, ...)
    local arguments = { ... }
    local answer = table.remove(arguments)
    table.insert(arguments, function(result, problem)
      give = function()
        answer(result, problem)
      end
    end)
    return ask(self, unpack(arguments))
  end
  return function()
    wait_for(function()
      return give ~= nil
    end)
    repo[method] = nil
    give()
  end
end

local function open_holding(dir, method)
  local git_repo, release = require("git.repo"), nil
  local open = git_repo.open
  git_repo.open = function(path, opened)
    return open(path, function(repo, problem)
      release = hold(repo, method)
      opened(repo, problem)
    end)
  end
  local window = helpers.await(function(done)
    require("git.window").open(dir, nil, done)
  end)
  git_repo.open = open
  return window, release
end

local function wait_for_log(window)
  wait_for(function()
    return window.picture and not window.loading
  end)
end

local function open_with_log_first(dir)
  local window, show_worktrees = open_holding(dir, "worktrees")
  wait_for_log(window)
  assert(not window.picture.entries[1].uncommitted)
  return window, function()
    show_worktrees()
    wait_for(function()
      return window.picture.entries[1].uncommitted
    end)
  end
end

local function hold_next_drawing()
  local run, finish = time_slices.run, nil
  time_slices.run = function(work, done)
    time_slices.run = run
    local stopped = false
    finish = function()
      if not stopped then
        run(work, done)
      end
    end
    return {
      stop = function()
        stopped = true
      end,
    }
  end
  return function()
    wait_for(function()
      return finish ~= nil
    end)
    finish()
  end, function()
    return finish ~= nil
  end
end

local function wait_for_message_field(window)
  wait_for(function()
    return window.editor.win ~= nil and vim.api.nvim_get_current_win() == window.editor.win
  end)
  equal(window.repo.root, window.shown.item.path)
end

local function open_with_worktrees_first(dir)
  local window, show_log = open_holding(dir, "refs")
  wait_for(function()
    return not window.reading_worktrees
  end)
  show_log()
  wait_for_log(window)
  return window
end

local function entry_at_cursor(window)
  return window.picture.entries[window.log:cursor()]
end

local function collect_loading_notes(window)
  wait_for(function()
    return window.details and not window.reading
  end)
  local later, notes = window.later, {}
  window.later = function(self, name, delay, action)
    later(self, name, delay, action)
    if name == "slow" then
      notes[#notes + 1] = action
    end
  end
  return notes
end

tests["a late loading note does not replace the details that have arrived"] = function()
  local window = open_with_worktrees_first(helpers.sample_repo())
  local notes = collect_loading_notes(window)
  local first, second = window.picture.entries[2], window.picture.entries[3]
  window.log:go_to(3)
  shown.show(window, { kind = "commit", item = first })
  shown.show(window, { kind = "commit", item = second })
  wait_for(function()
    return not window.reading
  end)
  equal(2, #notes)
  for _, note in ipairs(notes) do
    note()
  end
  equal(second.hash, window.details.commit and window.details.commit.hash)
  window:close()
end

tests["a late loading note does not appear when no commit is selected"] = function()
  local window = open_with_worktrees_first(helpers.sample_repo())
  local notes = collect_loading_notes(window)
  shown.show(window, { kind = "commit", item = window.picture.entries[2] })
  shown.show(window, nil)
  equal(1, #notes)
  notes[1]()
  equal({ note = "No commit is selected" }, window.details)
  window:close()
end

tests["the cursor starts on uncommitted changes that are found after the log is drawn"] = function()
  local window, show_worktrees = open_with_log_first(helpers.sample_repo())
  show_worktrees()
  equal(1, window.log:cursor())
  wait_for(function()
    return window.shown and window.shown.kind == "changes"
  end)
  window:close()
end

tests["the cursor starts on uncommitted changes that are found before the log is drawn"] = function()
  local window = open_with_worktrees_first(helpers.sample_repo())
  assert(window.picture.entries[1].uncommitted)
  equal(1, window.log:cursor())
  window:close()
end

tests["the cursor stays on the commit chosen before the uncommitted changes are found"] = function()
  local window, show_worktrees = open_with_log_first(helpers.sample_repo())
  local chosen = window.picture.entries[3]
  window.log:go_to(3)
  show_worktrees()
  equal(chosen.hash, entry_at_cursor(window).hash)
  window:close()
end

tests["the cursor stays on the commit it jumped to before the uncommitted changes are found"] = function()
  local window, show_worktrees = open_with_log_first(helpers.sample_repo())
  local newest = window.picture.entries[1]
  window.jump = newest.hash
  window:refresh()
  wait_for_log(window)
  show_worktrees()
  equal(newest.hash, entry_at_cursor(window).hash)
  window:close()
end

tests["uncommitted changes that appear after the window is open do not move the cursor"] = function()
  local repo = helpers.sample_repo()
  local newest = helpers.commit(repo, "Save everything")
  local window = open_with_worktrees_first(repo)
  equal(newest, entry_at_cursor(window).hash)
  helpers.write(repo .. "/later.txt", { "later" })
  window:refresh()
  wait_for(function()
    return window.picture.entries[1].uncommitted
  end)
  equal(newest, entry_at_cursor(window).hash)
  window:close()
end

tests["a waiting commit opens when its changes are found while the log is being drawn"] = function()
  local window, show_worktrees = open_holding(helpers.sample_repo(), "worktrees")
  local draw, is_drawing = hold_next_drawing()
  window:open_commit(window:here())
  wait_for(is_drawing)
  show_worktrees()
  local draw_changes = hold_next_drawing()
  draw()
  draw_changes()
  wait_for_message_field(window)
  window:close()
end

tests["a commit asked for before its changes are drawn in the log opens when they are"] = function()
  local window, show_worktrees = open_holding(helpers.sample_repo(), "worktrees")
  wait_for_log(window)
  local draw = hold_next_drawing()
  show_worktrees()
  actions.run("commit_files", window)
  draw()
  wait_for_message_field(window)
  window:close()
end

tests["a waiting commit opens after a failed first look at the worktrees"] = function()
  local git_repo, window = require("git.repo"), nil
  local open = git_repo.open
  git_repo.open = function(path, opened)
    return open(path, function(repo, problem)
      repo.worktrees = function(self, answer)
        self.worktrees = nil
        return self:worktrees(function()
          answer(nil, "held back")
        end)
      end
      opened(repo, problem)
    end)
  end
  window = helpers.await(function(done)
    require("git.window").open(helpers.sample_repo(), nil, done)
  end)
  git_repo.open = open
  window:open_commit(window:here())
  wait_for(function()
    return window.picture and not window.loading and not window.reading_worktrees
  end)
  equal({}, window.worktrees)
  window:refresh()
  wait_for_message_field(window)
  window:close()
end

tests["a commit opens when the checked out commit is older than the log shown"] = function()
  local repo = helpers.sample_repo()
  helpers.commit(repo, "Save everything")
  helpers.git(repo, "switch", "--quiet", "--detach", "v1")
  helpers.write(repo .. "/removed.txt", { "changed" })
  local window = open_with_worktrees_first(repo)
  window.limit = 2
  window:refresh()
  wait_for_log(window)
  equal(nil, window.picture.row_of[helpers.git(repo, "rev-parse", "v1")])
  actions.run("commit_files", window)
  wait_for_message_field(window)
  window:close()
end

tests["a pane opened while the log is being drawn does not stop the drawing"] = function()
  local window = open_with_worktrees_first(helpers.sample_repo())
  local draw, is_drawing = hold_next_drawing()
  window:refresh()
  wait_for(is_drawing)
  window:toggle_pane("tree")
  local refit = window.timers.refit
  wait_for(function()
    return not refit:is_active()
  end)
  vim.wait(20)
  draw()
  wait_for_log(window)
  equal(window.log:width(), window.picture.columns.width)
  window:close()
end

local function press_commit(window)
  vim.api.nvim_set_current_win(window.log.win)
  helpers.press("c")
end

tests["a commit asked for before the changes are read waits for them"] = function()
  local window, show_worktrees = open_holding(helpers.sample_repo(), "worktrees")
  wait_for_log(window)
  press_commit(window)
  equal(nil, window.message)
  show_worktrees()
  wait_for_message_field(window)
  window:close()
end

tests["a waiting commit does not interrupt a prompt"] = function()
  local window, show_worktrees = open_holding(helpers.sample_repo(), "worktrees")
  wait_for_log(window)
  press_commit(window)
  require("git.filters").open(window, "text")
  local prompt = vim.api.nvim_get_current_win()
  equal("editor", vim.api.nvim_win_get_config(prompt).relative)
  show_worktrees()
  wait_for(function()
    return not window.reading_worktrees and window.picture.entries[1].uncommitted and not window.commit_next
  end)
  equal(prompt, vim.api.nvim_get_current_win())
  vim.cmd.stopinsert()
  vim.api.nvim_win_close(prompt, true)
  window:close()
end

tests["a commit asked for before the changes are read keeps the filter when there is nothing to commit"] = function()
  local repo = helpers.sample_repo()
  helpers.commit(repo, "Save everything")
  local window, show_worktrees = open_holding(repo, "worktrees")
  wait_for_log(window)
  window:set_filter("text", "everything")
  wait_for_log(window)
  press_commit(window)
  equal(nil, window.message)
  show_worktrees()
  wait_for(function()
    return window.message ~= nil
  end)
  equal("No changes to commit in " .. vim.fs.basename(repo), window.message.text)
  equal({ text = "everything" }, window.filter)
  window:close()
end

tests["a commit asked for while the changes are read again sees the new ones"] = function()
  local repo = helpers.sample_repo()
  helpers.commit(repo, "Save everything")
  local window = open_with_worktrees_first(repo)
  press_commit(window)
  equal("No changes to commit in " .. vim.fs.basename(repo), window.message.text)
  window.message = nil
  helpers.write(repo .. "/later.txt", { "later" })
  local show_worktrees = hold(window.repo, "worktrees")
  window.next_worktrees = 0
  require("git.window.load").tick(window)
  press_commit(window)
  equal(nil, window.message)
  show_worktrees()
  wait_for_message_field(window)
  window:close()
end

tests["changes that cannot be read are not called missing"] = function()
  local window = open_with_worktrees_first(helpers.sample_repo())
  local here = window:here()
  here.changes, here.problem = nil, "fatal: held back"
  press_commit(window)
  equal("Cannot read the changes in " .. here.name, window.message.text)
  window:close()
end

local function selected_branch_row(window)
  return window.tree.rows[window.tree:cursor()].key
end

tests["the branches start on HEAD when the log arrives before the worktrees"] = function()
  local window, show_worktrees = open_with_log_first(helpers.sample_repo())
  window:toggle_pane("tree")
  equal("HEAD", selected_branch_row(window))
  show_worktrees()
  equal("HEAD", selected_branch_row(window))
  window:close()
end

tests["the branches start on HEAD when the worktrees arrive before the log"] = function()
  local window, show_log = open_holding(helpers.sample_repo(), "refs")
  window:toggle_pane("tree")
  wait_for(function()
    return not window.reading_worktrees
  end)
  equal({}, window.tree.rows)
  show_log()
  wait_for_log(window)
  equal("HEAD", selected_branch_row(window))
  window:close()
end

tests["the branches keep the row chosen before the worktrees arrive"] = function()
  local window, show_worktrees = open_with_log_first(helpers.sample_repo())
  window:toggle_pane("tree")
  for row, line in ipairs(window.tree.rows) do
    if line.key == "branch feature" then
      window.tree:go_to(row)
    end
  end
  show_worktrees()
  equal("branch feature", selected_branch_row(window))
  window:close()
end

tests["branches first shown after loading start on HEAD too"] = function()
  local window = open_with_worktrees_first(helpers.sample_repo())
  equal(false, window.tree:visible())
  window:toggle_pane("tree")
  equal("HEAD", selected_branch_row(window))
  window:close()
end

local function text_of(pane)
  return table.concat(pane.texts, "\n")
end

local function open_loaded(dir)
  local window = open_with_worktrees_first(dir)
  window:toggle_pane("tree")
  window:toggle_pane("details")
  wait_for(function()
    return window.details and not window.reading
  end)
  return window
end

local function select_in_tree(window, name)
  for row, text in ipairs(window.tree.texts) do
    if text:find(name, 1, true) then
      window.tree:go_to(row)
      require("git.window.navigation").follow(window, window.tree)
      return
    end
  end
  error("no " .. name .. " in the tree")
end

local function let_it_settle()
  vim.wait(150)
end

local function wait_for_shown(window, kind, hash)
  wait_for(function()
    local target = window.shown
    return target and target.kind == kind and (not hash or target.item.hash == hash) and not window.reading
  end)
end

local function refresh(window)
  window:refresh()
  wait_for_log(window)
  let_it_settle()
end

local function open_with_stash()
  local repo = helpers.sample_repo()
  helpers.git(repo, "stash", "push", "--message", "Half done")
  local window = open_loaded(repo)
  local stash = window.refs.stashes[1]
  select_in_tree(window, "Half done")
  wait_for_shown(window, "stash", stash.hash)
  return window, repo, stash
end

tests["a refresh keeps the details of the selected stash"] = function()
  local window, _, stash = open_with_stash()
  refresh(window)
  equal({ "stash", stash.hash }, { window.shown.kind, window.shown.item.hash })
  equal(stash.hash, window.details.stash.hash)
  window:close()
end

tests["a refresh right after a stash is selected still shows the stash"] = function()
  local repo = helpers.sample_repo()
  helpers.git(repo, "stash", "push", "--message", "Half done")
  local window = open_loaded(repo)
  local log_view = require("git.window.log_view")
  select_in_tree(window, "Half done")
  log_view.draw(window, window.data, function() end)
  let_it_settle()
  equal("stash", window.shown.kind)
  window:close()
end

tests["the details tell the new number of a stash after another one is made"] = function()
  local window, repo, stash = open_with_stash()
  helpers.write(repo .. "/later.txt", { "later" })
  helpers.git(repo, "stash", "push", "--include-untracked", "--message", "Made later")
  refresh(window)
  equal(stash.hash, window.shown.item.hash)
  local info = text_of(window.info)
  assert(info:find("stash@{1}, made on main", 1, true), info)
  window:close()
end

tests["the details go back to the log when the selected stash is gone"] = function()
  local window, repo = open_with_stash()
  helpers.git(repo, "stash", "drop")
  refresh(window)
  equal({ "commit", entry_at_cursor(window).hash }, { window.shown.kind, window.shown.item.hash })
  window:close()
end

tests["a refresh keeps the details of a selected branch that is not in the log"] = function()
  local repo = helpers.sample_repo()
  local function move_side(message)
    local hash = helpers.git(repo, "commit-tree", "-m", message, "main^{tree}", "-p", "main")
    helpers.git(repo, "update-ref", "refs/heads/side", hash)
    return hash
  end
  local first = move_side("First on side")
  local window = open_loaded(repo)
  window:set_filter("branch", window.refs.locals[1])
  wait_for_log(window)
  let_it_settle()
  select_in_tree(window, "side")
  wait_for_shown(window, "commit", first)
  refresh(window)
  equal(first, window.shown.item.hash)
  local second = move_side("Second on side")
  refresh(window)
  wait_for_shown(window, "commit", second)
  window:close()
end

tests["a new filter keeps the details of the stash selected in the focused branches"] = function()
  local window, _, stash = open_with_stash()
  vim.api.nvim_set_current_win(window.tree.win)
  for _, text in ipairs({ "feature switch", false }) do
    window:set_filter("text", text or nil)
    wait_for_log(window)
    let_it_settle()
    equal({ "stash", stash.hash }, { window.shown.kind, window.shown.item.hash })
  end
  window:close()
end

tests["a new filter shows the details of its first commit when the log has the focus"] = function()
  local window = open_with_stash()
  vim.api.nvim_set_current_win(window.log.win)
  window:set_filter("text", "feature switch")
  wait_for_log(window)
  let_it_settle()
  equal({ "commit", window.picture.entries[1].hash }, { window.shown.kind, window.shown.item.hash })
  window:close()
end

local function hold_drawing(start)
  local run, finish = time_slices.run, nil
  time_slices.run = function(work, done)
    return run(work, function(result)
      finish = function()
        done(result)
      end
    end)
  end
  start()
  wait_for(function()
    return finish ~= nil
  end)
  time_slices.run = run
  return finish
end

local function newest_subject(window)
  return vim.iter(window.picture.entries):find(function(entry)
    return not entry.uncommitted
  end).subject
end

local function open_with_held_picture()
  local repo = helpers.sample_repo()
  local window = open_loaded(repo)
  helpers.commit(repo, "Older")
  vim.api.nvim_set_current_win(window.log.win)
  vim.cmd("normal! V")
  local later, show_held = window.later, nil
  window.later = function(self, name, delay, action)
    if name ~= "present" then
      return later(self, name, delay, action)
    elseif self.loading then
      show_held = function()
        later(self, name, 0, action)
      end
    end
  end
  window:refresh()
  wait_for(function()
    return show_held ~= nil
  end)
  helpers.write(repo .. "/later.txt", { "later" })
  helpers.commit(repo, "Newer")
  vim.cmd("normal! \27")
  window.later = nil
  equal("Merge branch 'feature'", newest_subject(window))
  return window, function()
    show_held()
    let_it_settle()
  end
end

tests["a log held back during a selection does not replace a newer one"] = function()
  local window, show_held = open_with_held_picture()
  refresh(window)
  equal("Newer", newest_subject(window))
  show_held()
  equal("Newer", newest_subject(window))
  window:close()
end

tests["a log held back during a selection does not stop a newer one from loading"] = function()
  local window, show_held = open_with_held_picture()
  local release = hold(window.repo, "refs")
  window:refresh()
  show_held()
  release()
  wait_for_log(window)
  equal("Newer", newest_subject(window))
  window:close()
end

tests["a filter chosen while the log is being drawn is not lost"] = function()
  local window = open_loaded(helpers.sample_repo())
  let_it_settle()
  local finish_drawing = hold_drawing(function()
    window:refresh()
  end)
  window:set_filter("text", "feature switch")
  finish_drawing()
  wait_for_log(window)
  equal({ text = "feature switch" }, window.picture.filter)
  window:close()
end

local function close_during_hash_search(typed_in)
  local window, popup = open_loaded(helpers.sample_repo()), require("popup")
  local prompt, answer = popup.prompt, nil
  popup.prompt = function(opts)
    opts.submit(typed_in(window))
  end
  window.repo.resolve = function(_, _, found)
    answer = found
  end
  require("git.filters").open(window, "text")
  popup.prompt = prompt
  window:close()
  return window, answer
end

tests["a commit found by its hash after the window is closed is ignored"] = function()
  local hash
  local window, answer = close_during_hash_search(function(window)
    hash = window.picture.entries[3].hash
    return hash:sub(1, 8)
  end)
  answer(hash)
  equal(nil, window.loading)
end

tests["a hash that is not found after the window is closed starts no search by text"] = function()
  local window, answer = close_during_hash_search(function()
    return "deadbeef"
  end)
  answer(nil)
  equal({ nil, {} }, { window.loading, window.filter })
end

local function open_on_changes(repo)
  local window = open_loaded(repo)
  wait_for_shown(window, "changes")
  local reviews, later = {}, window.later
  window.open_review = function(opts)
    reviews[#reviews + 1] = opts
  end
  window.later = function(self, name, delay, action)
    later(self, name, name == "slow" and 60000 or delay, action)
  end
  return window, reviews
end

local function wait_for_reading(window, kind)
  wait_for(function()
    return window.shown.kind == kind and window.reading
  end)
end

local function open_moving_to_stash()
  local repo = helpers.sample_repo()
  helpers.git(repo, "stash", "store", "--message", "Half done", helpers.git(repo, "stash", "create", "Half done"))
  local window, reviews = open_on_changes(repo)
  local release = hold(window.repo, "stash_show")
  select_in_tree(window, "Half done")
  wait_for_reading(window, "stash")
  return window, reviews, release
end

local function open_file(window, path)
  for row, line in ipairs(window.files.rows) do
    if line.key == path then
      vim.api.nvim_set_current_win(window.files.win)
      window.files:go_to(row)
      return window:open_here()
    end
  end
  error("no " .. path .. " among the files")
end

tests["files opened before the stash has loaded belong to the changes still shown"] = function()
  local window, reviews = open_moving_to_stash()
  open_file(window, "src/fresh.lua")
  open_file(window, "src/report.lua")
  equal({
    { dir = window.repo.root, file = "src/fresh.lua" }, { dir = window.repo.root, file = "src/report.lua" },
  }, reviews)
  window:close()
end

tests["files opened after the stash has loaded belong to the stash"] = function()
  local window, reviews, release = open_moving_to_stash()
  release()
  open_file(window, "src/report.lua")
  equal({ "Stash: Half done", "src/report.lua" }, { reviews[1].title, reviews[1].file })
  window:close()
end

tests["details drawn again before a commit has loaded still describe the changes"] = function()
  local window = open_on_changes(helpers.sample_repo())
  hold(window.repo, "commit_details")
  window:go_to_entry(window.picture.entries[2])
  wait_for_reading(window, "commit")
  require("git.window.layout").fit(window)
  assert(text_of(window.info):find("^ Uncommitted changes\n"), text_of(window.info))
  window:close()
end

tests["a check box cannot be changed on the files of a commit while the changes load"] = function()
  local window = open_on_changes(helpers.sample_repo())
  local chosen = #require("git.window.draft").chosen_files(window)
  window:go_to_entry(window.picture.entries[4])
  wait_for_shown(window, "commit", window.picture.entries[4].hash)
  local release = hold(window.repo, "changes")
  window:go_to_entry(window.picture.entries[1])
  wait_for_reading(window, "changes")
  window:toggle_files(window.files.rows[1].files)
  release()
  equal(chosen, #require("git.window.draft").chosen_files(window))
  window:close()
end

return tests
