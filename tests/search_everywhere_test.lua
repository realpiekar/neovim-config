local commands = require("ui.search.everywhere.commands")
local editor = require("editor")
local helpers = require("helpers")
local listing = require("ui.search.everywhere.listing")
local recent = require("ui.search.recent")
local scratch = require("ui.scratch")
local text_scope = require("ui.search.text.scope")
local usage = require("ui.search.recent.usage")
local with_values = require("replacing").with_values
local tests = {}

local terminated = 15
local palette = { match = "<m>", muted = "", key = "", alert = "", on = "" }

local function in_project(files, action)
  local root = vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h")) .. "/project" .. vim.uv.hrtime()
  for _, file in ipairs(files) do
    helpers.write(root .. "/" .. file, { "one", "two", "three" })
  end
  vim.fn.mkdir(root .. "/state", "p")
  with_values(vim.env, { XDG_STATE_HOME = root .. "/state" }, function()
    action(root)
    usage.save()
  end)
  vim.cmd("silent! %bwipeout!")
end

local function plain(row)
  return (row:gsub("^[^\t]*\t", ""):gsub("\27%[0m", ""):gsub("<m>", ""))
end

local function with_plain_icons(action)
  with_values(package.loaded, {
    ["fzf-lua.devicons"] = { get_devicon = function()
      return "*"
    end },
  }, action)
end

local function shown(source, text)
  return vim.tbl_map(plain, source.rows(text, palette))
end

local function read_listing(root, command)
  local changes, found = 0, nil
  found = listing.open(root, command, function()
    changes = changes + 1
  end)
  assert(vim.wait(5000, function()
    return found.process == nil
  end, 5))
  return found, changes
end

tests["the listing reads the output of any command and keeps it for the next time"] = function()
  in_project({ "a.lua", "b/c.lua" }, function(root)
    local found, changes = read_listing(root, "printf './a.lua\\nb/c.lua\\n'")
    helpers.equal({ "a.lua", "b/c.lua" }, found.list.text)
    helpers.equal(1, changes)
    local again, changes_again = read_listing(root, "printf './a.lua\\nb/c.lua\\n'")
    helpers.equal({ "a.lua", "b/c.lua" }, again.list.text)
    helpers.equal(0, changes_again)
  end)
end

tests["the listing notices new files"] = function()
  in_project({ "a.lua" }, function(root)
    local command = "find . -name '*.lua'"
    read_listing(root, command)
    helpers.write(root .. "/b.lua", {})
    local found, changes = read_listing(root, command)
    helpers.equal(1, changes)
    helpers.equal({ ["a.lua"] = true, ["b.lua"] = true }, { [found.list.text[1]] = true, [found.list.text[2]] = true })
  end)
end

tests["only the last list stays in memory"] = function()
  in_project({}, function(root)
    local lists = setmetatable({}, { __mode = "k" })
    for number = 1, 3 do
      lists[read_listing(root, "echo " .. number).list] = number
    end
    collectgarbage()
    collectgarbage()
    helpers.equal({ 3 }, vim.tbl_values(lists))
  end)
end

tests["closing the window stops a search that still runs"] = function()
  in_project({ "a.lua" }, function(root)
    local found = listing.open(root, "tail -f a.lua", function() end)
    local process = found.process
    assert(vim.wait(5000, function()
      return found.list.count > 0
    end, 5))
    listing.close(found)
    helpers.equal(nil, found.process)
    helpers.equal(terminated, (process:wait(5000) or {}).signal)
  end)
end

tests["recent files start with the previous one and leave out the present one"] = function()
  in_project({ "a.lua", "b.lua", "c.lua" }, function(root)
    for _, name in ipairs({ "a.lua", "b.lua", "c.lua" }) do
      vim.cmd.edit(root .. "/" .. name)
    end
    with_values(vim.v, { oldfiles = { root .. "/gone.lua", "/elsewhere/x.lua" } }, function()
      local paths = recent.paths(root, vim.fn.bufnr("#"), root .. "/c.lua")
      helpers.equal(root .. "/b.lua", paths[1])
      helpers.equal(2, #paths)
    end)
  end)
end

tests["scratch files are never recent, wherever they were seen"] = function()
  in_project({ "a.lua", "scratch/open.md", "scratch/visited.md", "scratch/old.md" }, function(root)
    vim.cmd.edit(root .. "/a.lua")
    vim.cmd.edit(root .. "/scratch/open.md")
    usage.visit(root .. "/scratch/visited.md", os.time())
    with_values(scratch.config, { root = root .. "/scratch" }, function()
      with_values(vim.v, { oldfiles = { root .. "/scratch/old.md" } }, function()
        helpers.equal({ root .. "/a.lua" }, recent.paths(root))
        helpers.equal({ "a.lua" }, text_scope.recent_files(vim.api.nvim_get_current_buf(), root))
        assert(not table.concat(recent.paths(nil), "\n"):find("/scratch/", 1, true))
      end)
    end)
  end)
end

tests["visits are remembered between sessions and fade with time"] = function()
  in_project({ "often.lua", "once.lua", "old.lua" }, function(root)
    local now_s = os.time()
    for _ = 1, 5 do
      usage.visit(root .. "/often.lua", now_s)
      usage.visit(root .. "/once.lua", now_s)
      usage.visit(root .. "/often.lua", now_s)
    end
    usage.visit(root .. "/old.lua", now_s - 90 * 24 * 60 * 60)
    usage.save()
    local bonuses = usage.bonuses(root, now_s)
    assert(bonuses["often.lua"] > bonuses["once.lua"] and bonuses["once.lua"] > bonuses["old.lua"])
    assert(bonuses["often.lua"] <= 120 and bonuses["old.lua"] < 5)
    helpers.equal(root .. "/old.lua", usage.by_time(usage.entries())[3])
  end)
end

local function with_file_list(root, options, action)
  with_plain_icons(function()
    local source = require("ui.search.everywhere.sources.files").new(vim.tbl_extend("error", options, {
      cwd = root, present = root .. "/present.lua",
    }))
    local changed = false
    source.open(function()
      changed = true
    end)
    assert(vim.wait(5000, function()
      return changed
    end, 5))
    action(source)
    source.close()
  end)
end

tests["the file list shows recent files first, then finds the rest by name"] = function()
  in_project({ "x/recent.lua", "a.lua", "b.lua", "present.lua" }, function(root)
    vim.cmd.edit(root .. "/x/recent.lua")
    vim.cmd.edit(root .. "/present.lua")
    with_file_list(root, { command = function()
      return "find . -name '*.lua'"
    end }, function(source)
      helpers.equal({ "* recent.lua  x", "* a.lua", "* b.lua", "* present.lua" }, shown(source, ""))
      helpers.equal("a.lua:2:3:", source.rows("a.lua:2:3", palette)[1]:match("^[^\t]*"))
    end)
  end)
end

tests["a list of tracked files gets no other recent files"] = function()
  in_project({ "tracked.lua", "recent.lua", "other.lua" }, function(root)
    vim.cmd.edit(root .. "/recent.lua")
    vim.cmd.edit(root .. "/other.lua")
    with_file_list(root, { has_fixed_files = true, command = function()
      return "printf 'tracked.lua\\nother.lua\\n'"
    end }, function(source)
      helpers.equal({ "* other.lua", "* tracked.lua" }, shown(source, ""))
    end)
  end)
end

tests["open files mark unsaved ones and can be closed"] = function()
  in_project({ "a.lua", "b.lua", "c.lua" }, function(root)
    for _, name in ipairs({ "a.lua", "b.lua", "c.lua" }) do
      vim.cmd.edit(root .. "/" .. name)
    end
    vim.bo[vim.fn.bufnr(root .. "/a.lua")].modified = true
    local closed = {}
    with_plain_icons(function()
      local source = require("ui.search.everywhere.sources.buffers").new({ cwd = root, present_buf = vim.api.nvim_get_current_buf() })
      source.open()
      helpers.equal({ "* a.lua  ●" }, shown(source, "a.lua"))
      helpers.equal("* c.lua  (this file)", shown(source, "")[3])
      local warnings = editor.with_messages(function()
        with_values(package.loaded, { snacks = { bufdelete = function(buf)
          table.insert(closed, vim.fs.basename(vim.fn.bufname(buf)))
        end } }, function()
          source.actions["ctrl-x"].run(vim.tbl_map(function(row)
            return row:match("^[^\t]*")
          end, source.rows("", palette)))
        end)
      end)
      helpers.equal({ "Not closed, it has unsaved changes: a.lua" }, warnings)
    end)
    table.sort(closed)
    helpers.equal({ "b.lua", "c.lua" }, closed)
  end)
end

tests["commands show their keys and run"] = function()
  local ran = 0
  vim.keymap.set("n", "gz9", function()
    ran = ran + 1
  end, { desc = "Sample Mapping" })
  vim.keymap.set("n", "gz8", "<Nop>")
  vim.keymap.set("n", "gz7<LeftMouse>", "<Nop>", { desc = "Mouse Mapping" })
  local found = vim.tbl_filter(function(command)
    return command.keys:find("^gz") ~= nil
  end, commands.read(0))
  helpers.equal({ "Sample Mapping", "gz9" }, { found[1].title, found[1].keys })
  helpers.equal(1, #found)
  found[1].run()
  vim.api.nvim_feedkeys("", "x", false)
  helpers.equal(1, ran)
  vim.keymap.del("n", "gz9")
  vim.keymap.del("n", "gz8")
  vim.keymap.del("n", "gz7<LeftMouse>")
end

return tests
