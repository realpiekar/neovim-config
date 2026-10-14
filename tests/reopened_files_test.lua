local helpers = require("helpers")
local editor = require("child_editor")
local equal = helpers.equal
local tests = {}

local setup = [[
  require("config.temporary_files").directories = {}
  require("config.reopened_files").setup()
]]

local function numbered(count)
  return vim.tbl_map(function(number)
    return "line " .. number
  end, vim.fn.range(1, count))
end

local function project(files)
  local directory = vim.fn.tempname()
  vim.fn.mkdir(directory .. "/work", "p")
  for name, lines in pairs(files) do
    helpers.write(directory .. "/work/" .. name, lines)
  end
  vim.fn.mkdir(directory .. "/state", "p")
  local function open(...)
    return editor.open({ setup = setup, directory = directory .. "/work", state = directory .. "/state", arguments = { ... } })
  end
  return open, directory .. "/work/"
end

local function text(nvim)
  return nvim:run("return vim.api.nvim_buf_get_lines(0, 0, -1, false)")
end

tests["undo works after a restart"] = function()
  local open = project({ ["a.txt"] = { "one" } })
  local nvim = open("a.txt")
  nvim:type("otwo<Esc>")
  nvim:type("othree<Esc>:write<CR>")
  nvim:close()
  nvim = open("a.txt")
  equal({ "one", "two", "three" }, text(nvim))
  nvim:type("u")
  equal({ "one", "two" }, text(nvim))
  nvim:type("u")
  equal({ "one" }, text(nvim))
  nvim:close()
end

tests["undo takes back a change made by another program, also after a restart"] = function()
  local open, work = project({ ["a.txt"] = { "one" } })
  local nvim = open("a.txt")
  helpers.write(work .. "a.txt", { "one", "from an agent" })
  nvim:run("vim.cmd.checktime()")
  equal({ "one", "from an agent" }, text(nvim))
  nvim:close()
  nvim = open("a.txt")
  nvim:type("u")
  equal({ "one" }, text(nvim))
  nvim:close()
end

tests["a file changed while closed opens without its history and without a message"] = function()
  local open, work = project({ ["a.txt"] = { "one" } })
  local nvim = open("a.txt")
  nvim:type("otwo<Esc>:write<CR>")
  nvim:close()
  helpers.write(work .. "a.txt", { "other" })
  nvim = open("a.txt")
  equal("", nvim:run("return vim.fn.execute('messages')"))
  nvim:type("u")
  equal({ "other" }, text(nvim))
  nvim:close()
end

tests["a new file keeps its history from the first save"] = function()
  local open = project({})
  local nvim = open()
  nvim:type("ione<Esc>otwo<Esc>:write a.txt<CR>")
  nvim:close()
  nvim = open("a.txt")
  nvim:type("u")
  equal({ "one" }, text(nvim))
  nvim:close()
end

tests["only lasting files of a usual size keep a history"] = function()
  local deep_folder = ("d"):rep(100) .. "/"
  local names = {
    lasting = "a.txt", commit = "bare/COMMIT_EDITMSG", rebase = "repo/.git/rebase-merge/git-rebase-todo", large = "large.txt",
    long_name = deep_folder:rep(3) .. "a.txt", secrets = ".env.local", key = "server.pem",
  }
  local open, work = project({
    [names.lasting] = { "text" }, [names.commit] = { "text" }, [names.rebase] = { "text" }, [names.long_name] = { "text" },
    [names.secrets] = { "TOKEN=text" }, [names.key] = { "text" },
    [names.large] = { ("x"):rep(2 * 1024 * 1024) },
  })
  local nvim = open()
  local kept = nvim:run([[
    return vim.tbl_map(function(name)
      vim.cmd.edit(name)
      return vim.bo.undofile
    end, ...)
  ]], names)
  equal({
    lasting = true, commit = false, rebase = false, large = false, long_name = false, secrets = false, key = false,
  }, kept)
  local temporary = nvim:run([[
    require("config.temporary_files").directories = { ... }
    vim.cmd("edit a.txt | edit!")
    return vim.bo.undofile
  ]], work)
  equal(false, temporary)
  nvim:close()
end

tests["old undo files are removed, nothing else"] = function()
  local directory = vim.fn.tempname()
  local now = os.time()
  local ages_days = { ["%old"] = 100, ["%recent"] = 80, ["notes.txt"] = 100 }
  for name, days in pairs(ages_days) do
    helpers.write(directory .. "/" .. name, { "" })
    vim.uv.fs_utime(directory .. "/" .. name, now, now - days * 24 * 60 * 60)
  end
  require("config.reopened_files.undo_history").remove_old(directory):wait()
  equal({ "%recent", "notes.txt" }, vim.fn.readdir(directory))
end

tests["a history that grew too long is no longer written"] = function()
  local long_line = ("x"):rep(1000 * 1000)
  local open, work = project({ ["a.txt"] = { long_line } })
  local nvim = open("a.txt")
  local history = nvim:run("return vim.fn.undofile('a.txt')")
  local kept = {}
  for change = 1, 12 do
    helpers.write(work .. "a.txt", { long_line, "change " .. change })
    nvim:run("vim.cmd.checktime()")
    kept[change] = vim.uv.fs_stat(history) ~= nil
  end
  equal({ true, false, false }, { kept[1], kept[12], nvim:run("return vim.bo.undofile") })
  nvim:type("u")
  equal("change 11", text(nvim)[2])
  nvim:run("vim.cmd('silent write!')")
  equal(nil, vim.uv.fs_stat(history))
  nvim:close()
end

local function leave_at(open, file, keys)
  local nvim = open(file)
  nvim:type(keys)
  nvim:close()
end

tests["a file opens at its last place"] = function()
  local open = project({ ["a.txt"] = numbered(300) })
  leave_at(open, "a.txt", "150G4l")
  local nvim = open("a.txt")
  equal({ top = 137, line = 150 }, nvim:view())
  equal(5, nvim:run("return vim.fn.col('.')"))
  nvim:type("20G")
  nvim:close()
  nvim = open("a.txt")
  equal({ top = 1, line = 20 }, nvim:view())
  nvim:type("G")
  nvim:close()
  nvim = open("a.txt")
  equal({ top = 273, line = 300 }, nvim:view())
  nvim:close()
end

tests["a place asked for wins over the last one"] = function()
  local open = project({ ["a.txt"] = numbered(300), ["errors.txt"] = { "a.txt:40:1: wrong" } })
  leave_at(open, "a.txt", "150G")
  for _, case in ipairs({
    { 1, "+1", "a.txt" }, { 10, "+10", "a.txt" }, { 12, "+/line 12", "a.txt" }, { 7, "-c", "7", "a.txt" }, { 40, "-q", "errors.txt" },
  }) do
    local nvim = open(unpack(case, 2))
    equal(case[1], nvim:view().line)
    nvim:type("150G")
    nvim:close()
  end
  for line, command in pairs({
    [1] = "edit a.txt | call cursor(1, 1)", [10] = "edit +10 a.txt", [12] = "edit +/line\\ 12 a.txt",
    [40] = "cgetfile errors.txt | cfirst",
  }) do
    local nvim = open()
    nvim:type(":" .. command .. "<CR>")
    equal(line, nvim:view().line)
    nvim:type("150G")
    nvim:close()
  end
end

tests["commit messages and diffs open at the start"] = function()
  local open = project({ ["COMMIT_EDITMSG"] = numbered(300), ["a.txt"] = numbered(300), ["b.txt"] = numbered(300) })
  leave_at(open, "COMMIT_EDITMSG", "150G")
  leave_at(open, "a.txt", "150G")
  local nvim = open("COMMIT_EDITMSG")
  equal({ top = 1, line = 1 }, nvim:view())
  nvim:close()
  nvim = open("-d", "a.txt", "b.txt")
  equal({ top = 1, line = 1 }, nvim:view())
  nvim:close()
end

tests["a place behind the end of the file is ignored"] = function()
  local open, work = project({ ["a.txt"] = numbered(300) })
  leave_at(open, "a.txt", "150G")
  helpers.write(work .. "a.txt", numbered(20))
  local nvim = open("a.txt")
  equal({ top = 1, line = 1 }, nvim:view())
  equal("", nvim:run("return vim.fn.execute('messages')"))
  nvim:close()
end

tests["a closed fold opens at the last place"] = function()
  local open = project({ ["a.txt"] = numbered(300) })
  leave_at(open, "a.txt", "150G")
  local nvim = open("--cmd", "autocmd BufWinEnter * setlocal foldmethod=manual | 140,160fold", "a.txt")
  equal(-1, nvim:run("return vim.fn.foldclosed('.')"))
  equal(150, nvim:view().line)
  nvim:close()
end

tests["coming back to a file shows the same lines"] = function()
  local open = project({ ["a.txt"] = numbered(300), ["b.txt"] = numbered(300) })
  local nvim = open("a.txt")
  nvim:type("150Gzt")
  for _, way_back in ipairs({ "<C-^>", ":buffer a.txt<CR>", ":edit a.txt<CR>" }) do
    nvim:type(":edit b.txt<CR>")
    nvim:type(way_back)
    equal({ top = 150, line = 150 }, nvim:view())
  end
  nvim:type(":edit!<CR>")
  equal({ top = 150, line = 150 }, nvim:view())
  nvim:close()
end

return tests
