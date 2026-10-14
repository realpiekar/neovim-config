local editor = require("editor")
local helpers = require("helpers")
local header = require("ui.search.text.header")
local scopes = require("ui.search.text.scope")

local tests = {}

vim.opt.rtp:append(vim.fn.stdpath("data") .. "/lazy/fzf-lua")
local sessions = require("ui.search.text.session")

local plain_look = { key = "", muted = "", on = "*", reset = "" }

local function in_project(run)
  local project, before = helpers.empty_repo(), vim.fn.getcwd()
  for _, name in ipairs({ "one", "two", "three" }) do
    helpers.write(("%s/src/%s.lua"):format(project, name), { name })
  end
  editor.close_everything()
  vim.cmd.cd(project)
  local ok, problem = xpcall(run, debug.traceback, project)
  vim.cmd.cd(before)
  editor.close_everything()
  assert(ok, problem)
end

local function add_buffer(path, lines)
  local buf = path and vim.fn.bufadd(path) or vim.api.nvim_create_buf(true, false)
  vim.fn.bufload(buf)
  vim.bo[buf].buflisted = true
  if lines then
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  end
  return buf
end

tests["unsaved buffers are searched as copies, saved ones where they are"] = function()
  in_project(function(project)
    local outside, folder = vim.uv.fs_realpath(vim.fs.dirname(vim.fn.tempname())) .. "/outside.lua", vim.fn.tempname()
    helpers.write(outside, { "outside" })
    local saved, elsewhere = add_buffer("src/one.lua"), add_buffer(outside)
    local changed, unnamed = add_buffer("src/two.lua", { "changed" }), add_buffer(nil, { "note" })
    local files, unsaved = scopes.buffer_files({ saved, elsewhere, changed, unnamed }, project, folder)
    local changed_copy = ("%s/buffer%d/src/two.lua"):format(folder, changed)
    local unnamed_copy = ("%s/buffer%d/[No Name]"):format(folder, unnamed)
    helpers.equal({ "src/one.lua", outside, changed_copy, unnamed_copy }, files)
    helpers.equal({
      [changed_copy] = { buf = changed, entry_prefix = ("[%d]\u{2002}"):format(changed), name = "src/two.lua" },
      [unnamed_copy] = { buf = unnamed, entry_prefix = ("[%d]\u{2002}"):format(unnamed), name = "[No Name]" },
    }, unsaved)
    helpers.equal({ { "changed" }, { "note" } }, { vim.fn.readfile(changed_copy), vim.fn.readfile(unnamed_copy) })
  end)
end

tests["recent files are the ones of the project, the present one first, each once"] = function()
  local oldfiles = vim.v.oldfiles
  in_project(function(project)
    local one, two = add_buffer("src/one.lua"), add_buffer("src/two.lua")
    vim.v.oldfiles = {
      project .. "/src/two.lua", "/elsewhere/four.lua", project .. "/.git/COMMIT_EDITMSG", project .. "/src/three.lua",
    }
    helpers.equal({ "src/two.lua", "src/one.lua", "src/three.lua" }, scopes.recent_files(two, project))
    helpers.equal({ "src/one.lua", "src/two.lua", "src/three.lua" }, scopes.recent_files(one, project))
    vim.v.oldfiles = vim.tbl_map(function(number)
      local path = ("%s/%d.lua"):format(project, number)
      helpers.write(path, { "return 1" })
      return path
    end, vim.fn.range(100))
    helpers.equal(60, #scopes.recent_files(one, project))
  end)
  vim.v.oldfiles = oldfiles
end

local function scopes_after(session, presses)
  local visited = {}
  for press = 1, presses do
    sessions.next_scope(session)
    visited[press] = session.scope
  end
  return visited
end

tests["Ctrl-X goes round the scopes and skips the folder when there is no file"] = function()
  local changed_list = vim.fn.tempname()
  helpers.write(changed_list, { "old list" })
  local session = { scope = "project", folder = "/project/src", changed_list = changed_list }
  helpers.equal({ "folder", "open", "changed", "project" }, scopes_after(session, 4))
  helpers.equal(nil, vim.uv.fs_stat(changed_list))
  session = { scope = "project", changed_list = changed_list }
  helpers.equal({ "open", "changed", "project" }, scopes_after(session, 3))
  session = { scope = "file", changed_list = changed_list }
  helpers.equal({ "project" }, scopes_after(session, 1))
end

tests["the header names every key and marks what is on"] = function()
  in_project(function(project)
    local session = { colors = plain_look, switches = {}, scope = "project", cwd = project, folder = project .. "/src" }
    helpers.equal(
      "^L Match case  ^O Words  ^R Regex  ^X Project  ^G Filter results  ^Q Keep as list", header.text(session)
    )
    session.switches.word, session.scope, session.filtering = true, "folder", true
    helpers.equal(
      "^L Match case  ^O * Words   ^R Regex  ^X * Folder src   ^G * Filter results   ^Q Keep as list", header.text(session)
    )
    session = { colors = plain_look, switches = {}, scope = "project", cwd = project .. "/src" }
    assert(header.text(session):find("^X Folder src", 1, true), "another project is not named")
  end)
end

tests["the request follows the scope and the filter"] = function()
  in_project(function(project)
    vim.cmd.edit("src/one.lua")
    local session = sessions.new({})
    session.colors, session.columns = plain_look, 80
    local function written()
      sessions.write(session)
      local request = vim.json.decode(table.concat(vim.fn.readfile(session.request)))
      return { request.layout, request.scope.folder or "", request.recent[1] or "" }
    end
    helpers.equal({ "grouped", "", "src/one.lua" }, written())
    sessions.next_scope(session)
    session.filtering = true
    helpers.equal({ "single", project .. "/src", "src/one.lua" }, written())
  end)
end

return tests
