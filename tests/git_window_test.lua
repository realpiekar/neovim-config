local helpers = require("helpers")
local tests = {}
local equal = helpers.equal

package.loaded["nvim-web-devicons"] = package.loaded["nvim-web-devicons"] or {
  get_icon = function()
    return "i", "Icon"
  end,
}

local function texts(rows)
  return vim.iter(rows):map(function(row)
    return (require("git.chunks").text(row):gsub("%s+$", ""))
  end):totable()
end

tests["the panes follow the size of the screen"] = function()
  local plan = require("git.window.layout").plan
  equal({ tree = true, details = "right" }, plan(170, 46, {}))
  equal({ tree = true, details = "below" }, plan(120, 46, {}))
  equal({ tree = false, details = nil }, plan(90, 24, {}))
end

tests["a wanted pane wins over the size of the screen"] = function()
  local plan = require("git.window.layout").plan
  equal({ tree = true, details = "below" }, plan(90, 24, { tree = true, details = true }))
  equal({ tree = false, details = nil }, plan(170, 46, { tree = false, details = false }))
end

tests["a bar pushes its right part to the edge"] = function()
  local bars = require("git.window.bars")
  local row = bars.spread(10, { { "ab" } }, { { "ź" } })
  equal({ "ab", "       ", "ź" }, { row[1][1], row[2][1], row[3][1] })
  equal({ "abcdef", "", "ghijkl" }, vim.tbl_map(function(chunk)
    return chunk[1]
  end, bars.spread(10, { { "abcdef" } }, { { "ghijkl" } })))
end

tests["a bar takes the first variant that fits, or the last one"] = function()
  local bars = require("git.window.bars")
  local variants = { { left = { { "long left" } }, right = { { "long right" } } }, { left = { { "short" } }, right = {} } }
  equal({ "long left long right" }, texts({ bars.first_fitting(20, variants) }))
  equal({ "short" }, texts({ bars.first_fitting(10, variants) }))
  equal({ "short" }, texts({ bars.first_fitting(2, variants) }))
end

local function file(path, fields)
  return vim.tbl_extend("force", { path = path, status = "M", added = 1, removed = 0 }, fields or {})
end

tests["the files are a tree with folders first and single folders joined"] = function()
  local files = { file("z.lua"), file("src/deep/a.lua"), file("src/deep/b.lua", { status = "D", added = 0, removed = 2 }) }
  local rows = require("git.file_list").rows(files, 30, {})
  equal({
    " \u{e5ff} src/deep",
    " ├╴i a.lua             +1  M",
    " └╴i b.lua             -2  D",
    " i z.lua               +1  M",
  }, texts(rows))
  equal({ "files/src/deep/", 0, true, 2 }, { rows[1].fold, rows[1].depth, rows[1].open, #rows[1].files })
end

tests["a folded folder tells how many files it hides"] = function()
  local rows = require("git.file_list").rows({ file("src/a.lua"), file("src/b.lua") }, 30, { ["files/src/"] = false })
  equal({ " \u{e5ff} src               2 files" }, texts(rows))
end

tests["files Git does not track are a group of their own"] = function()
  local function state_of(files)
    return files[1].untracked and "off" or "on"
  end
  local files = { file("a.lua"), file("b.lua", { untracked = true, status = "?" }) }
  local rows = require("git.file_list").choices(files, 30, {}, state_of)
  equal({
    " \u{f0132} Changes            1 file",
    "   \u{f0132} i a.lua           +1  M",
    " \u{f0131} Not tracked        1 file",
    "   \u{f0131} i b.lua           +1  ?",
  }, texts(rows))
end

local function commit(fields)
  return vim.tbl_extend("force", {
    hash = ("a"):rep(40), message = "Subject", author = "Ann", email = "ann@example.invalid", time = 0,
    committer = "Ann", committer_email = "ann@example.invalid", committer_time = 0, parents = {},
  }, fields)
end

tests["the description joins wrapped lines and keeps lists"] = function()
  local long = ("word "):rep(12) .. "end"
  local message = "Subject\n\n" .. long .. "\nand more\n- item"
  local rows = require("git.details").commit(commit({ message = message }), nil, false, 40)
  equal({ " Subject", "", " " .. long .. " and more", " - item", "" }, vim.list_slice(texts(rows), 1, 5))
end

tests["the description links to the merged commits and to all branches"] = function()
  local details = require("git.details")
  local merge = commit({ parents = { ("b"):rep(40), ("c"):rep(40) }, branches = vim.split("a b c d e f g h", " ") })
  local rows = details.commit(merge, nil, false, 40)
  local expected = { " Merge of bbbbbbbb and cccccccc", "", " In 8 branches: a, b, c, d, e, f and 2 more" }
  equal(expected, vim.list_slice(texts(rows), #rows - 2))
  equal({ kind = "all_branches" }, rows[#rows][4][3])
  equal(" In 8 branches: a, b, c, d, e, f, g, h", vim.iter(texts(details.commit(merge, nil, true, 40))):last())
end

local function committing(files)
  local place = { path = vim.fn.tempname() }
  return { shown = { kind = "changes", item = place }, details = { path = place.path, files = files } }
end

tests["tracked files are chosen for the commit at first"] = function()
  local draft = require("git.window.draft")
  local files = { file("a"), file("b", { untracked = true }), file("nested", { untracked = true, own_history = true }) }
  local window = committing(files)
  equal({ files[1] }, draft.chosen_files(window))
  equal("mixed", draft.check_state(window, files))
  draft.toggle(window, files)
  equal("on", draft.check_state(window, files))
  equal({ files[1], files[2] }, draft.chosen_files(window))
  draft.toggle(window, files)
  equal("off", draft.check_state(window, files))
  equal(nil, draft.check_state(window, { files[3] }))
end

tests["nothing is committed during a merge or with conflicts"] = function()
  local draft = require("git.window.draft")
  local window = committing({})
  assert(draft.committing(window))
  window.shown.item.changes = { conflicts = 1 }
  equal(nil, draft.committing(window))
  window.shown.item = { path = "/x", operation = "merge" }
  equal(nil, draft.committing(window))
end

tests["files are found only in the file list, on a row that has them"] = function()
  local files_here, panes = require("git.window.commit").files_here, require("git.window.panes")
  local window, files, outside = committing({}), { file("a") }, vim.api.nvim_get_current_win()
  panes.create(window, "Test")
  window.files:open({ split = "below", win = 0, height = 5 })
  window.files:set_rows({ { { "a" }, files = files }, { { "No files" } } })
  vim.api.nvim_set_current_win(window.files.win)
  equal(files, files_here(window))
  window.files:go_to(2)
  equal(nil, files_here(window))
  vim.api.nvim_set_current_win(outside)
  equal(nil, files_here(window))
  panes.destroy(window)
end

tests["a check box left from the changes does nothing on a commit"] = function()
  local window = { shown = { kind = "commit", item = { hash = "a" } } }
  require("git.window.commit").toggle_files(window, { file("a") })
  equal({ kind = "commit", item = { hash = "a" } }, window.shown)
end

tests["the children of a commit start with its own branch"] = function()
  local targets = require("git.window.targets")
  local entries = {
    { hash = "m", parents = { "b", "a" } }, { hash = "b", parents = { "a" } }, { hash = "a", parents = { "gone" } },
  }
  local window = { picture = { entries = entries, row_of = { m = 1, b = 2, a = 3 } } }
  equal({ entries[2], entries[1] }, targets.children(window, entries[3]))
  equal({ entries[2], entries[3] }, targets.parents(window, entries[1]))
  equal({}, targets.parents(window, entries[3]))
end

tests["a log that has not loaded has no children and no selected commits"] = function()
  local targets = require("git.window.targets")
  equal({}, targets.children({}, { hash = "a", parents = {} }))
  equal({}, targets.commits_between({}, 1, 2))
end

tests["a commit outside the log has a menu like any other"] = function()
  local targets = require("git.window.targets")
  local window = { info = {}, shown = { kind = "commit", item = { hash = "a" } } }
  equal({ kind = "commit", item = { hash = "a", parents = {}, subject = "" } }, targets.in_pane(window, window.info, 1))
  window.shown.item = { hash = "a", parents = { "b" }, subject = "One" }
  equal(window.shown, targets.in_pane(window, window.info, 1))
end

tests["a pane writes only the lines that changed"] = function()
  local pane = require("git.pane").new("Test", {})
  pane:set_texts({ "a", "b", "c", "d" })
  local written = {}
  vim.api.nvim_buf_attach(pane.buf, false, {
    on_lines = function(_, _, _, first, last, new_last)
      written[#written + 1] = { first, last, new_last }
    end,
  })
  pane:set_texts({ "a", "x", "y", "d" })
  pane:set_texts({ "a", "x", "y", "d" })
  pane:set_texts({ "a", "d" })
  equal({ { 1, 3, 3 }, { 1, 3, 1 } }, written)
  equal({ "a", "d" }, vim.api.nvim_buf_get_lines(pane.buf, 0, -1, false))
  pane:destroy()
end

tests["a pane stays on the same item when its rows move"] = function()
  local pane = require("git.pane").new("Test", {})
  vim.cmd.split()
  pane:open({ split = "below", win = 0, height = 5 })
  local function rows(names)
    return vim.tbl_map(function(name)
      return { key = name, { name } }
    end, names)
  end
  pane:set_rows(rows({ "a", "b", "c" }))
  pane:go_to(2)
  pane:set_rows(rows({ "new", "a", "b", "c" }))
  equal(3, pane:cursor())
  pane:destroy()
  vim.cmd.only()
end

local function leftovers()
  local autocmds = vim.tbl_filter(function(autocmd)
    return autocmd.event ~= "SafeState"
  end, vim.api.nvim_get_autocmds({}))
  local found = {
    autocmds = #autocmds, buffers = #vim.api.nvim_list_bufs(), tabs = #vim.api.nvim_list_tabpages(), timer = 0,
  }
  vim.uv.walk(function(handle)
    if not handle:is_closing() then
      local kind = handle:get_type()
      found[kind] = (found[kind] or 0) + 1
    end
  end)
  return found
end

local function wait_for(condition)
  assert(vim.wait(60000, condition, 10), "timed out")
end

local function start_window(repo)
  return helpers.await(function(done)
    require("git.window").open(repo, nil, done)
  end)
end

local function open_window(repo)
  local window = start_window(repo)
  wait_for(function()
    return window.picture and not window.loading and not window.reading and not window.reading_worktrees
  end)
  return window
end

local function run_in_every_pane(window, id)
  local problems = {}
  for _, pane in ipairs({ window.log, window.tree, window.files, window.info }) do
    window.wanted = { tree = true, details = true }
    require("git.window.layout").arrange(window)
    vim.api.nvim_set_current_win(pane.win)
    local ok, problem = pcall(require("git.actions").run, id, window)
    if not ok then
      problems[#problems + 1] = id .. ": " .. problem
    end
  end
  return problems
end

tests["every key can be pressed before the window has loaded"] = function()
  local actions, popup, problems = require("git.actions"), require("popup"), {}
  local window, menu, dialog = start_window(helpers.sample_repo()), popup.menu, popup.dialog
  popup.menu, popup.dialog = function() end, function() end
  for id, action in pairs(actions.actions) do
    if action.direct and id ~= "close" then
      vim.list_extend(problems, run_in_every_pane(window, id))
    end
  end
  popup.menu, popup.dialog = menu, dialog
  equal(nil, window.data)
  actions.run("close", window)
  equal({}, problems)
end

tests["a commit asked for before the window has loaded opens when it has"] = function()
  local window = start_window(helpers.sample_repo())
  window:open_commit(window:here())
  wait_for(function()
    return vim.api.nvim_get_current_win() == window.editor.win
  end)
  equal(window.repo.root, window.shown.item.path)
  window:close()
end

tests["the window has every method that actions, flows and filters call"] = function()
  local window = open_window(helpers.sample_repo())
  local root = vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2))))
  local missing = {}
  for file in vim.fs.dir(root .. "/lua/git", { depth = math.huge }) do
    local source = file:find("%.lua$") and table.concat(vim.fn.readfile(root .. "/lua/git/" .. file), "\n") or ""
    for name in source:gmatch("window:([%w_]+)%(") do
      if type(window[name]) ~= "function" then
        missing[#missing + 1] = file .. " " .. name
      end
    end
  end
  window:close()
  equal({}, missing)
end

tests["the message of a commit opens in the editor"] = function()
  local popup = require("popup")
  local repo = helpers.sample_repo()
  local window, editor, title = open_window(repo), popup.editor, nil
  popup.editor = function(opts)
    title = opts.title
  end
  require("git.actions").run("edit_message", window, { kind = "commit", item = window.picture.entries[3] })
  local opened = vim.wait(60000, function()
    return title ~= nil
  end, 10)
  popup.editor = editor
  window:close()
  assert(opened and title:find("^Message of %x+ in main$"), title)
end

tests["a closed window leaves no timers, processes, autocommands or buffers"] = function()
  local repo = helpers.sample_repo()
  local guicursor, mousemoveevent = vim.o.guicursor, vim.o.mousemoveevent
  open_window(repo):close()
  wait_for(function()
    return leftovers().timer == 0
  end)
  local before = leftovers()
  local window = open_window(repo)
  window:toggle_pane("tree")
  window:toggle_pane("details")
  equal({ tree = true, details = "below" }, window.shape)
  window:say("Hello")
  window:refresh()
  local busy = leftovers()
  assert(busy.timer > 0 and busy.process > 0 and busy.autocmds > before.autocmds and busy.buffers > before.buffers)
  window:close()
  wait_for(function()
    return leftovers().timer == 0
  end)
  equal(before, leftovers())
  equal({ guicursor, mousemoveevent }, { vim.o.guicursor, vim.o.mousemoveevent })
end

return tests
