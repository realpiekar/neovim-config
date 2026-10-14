local files = require("ui.search.everywhere.sources.files")
local helpers = require("helpers")
local rows = require("ui.search.everywhere.rows")
local sessions = require("ui.search.everywhere.session")
local with_values = require("replacing").with_values
local tests = {}

local colors = { match = "", muted = "", key = "", alert = "", on = "<on>", reset = "" }

local function source(prefix, label)
  return {
    prefix = prefix, label = label,
    rows = function(text)
      return { "\t" .. label .. ":" .. text }
    end,
  }
end

local function new_session(sources)
  local session
  with_values(rows, { palette = function()
    return colors
  end }, function()
    session = sessions.new({ sources = sources })
  end)
  return session
end

local function answer(sources, query)
  local session = new_session(sources)
  local answered = sessions.answer(session, query):gsub("\27%[0m", "")
  helpers.equal(answered, (table.concat(vim.fn.readfile(session.file), "\n"):gsub("\27%[0m", "")))
  return vim.split(answered, "\n")
end

tests["the first character chooses what is searched and the header marks it"] = function()
  local sources = { source("", "Files"), source("$", "Buffers"), source(">", "Commands") }
  helpers.equal({ "\t$ Buffers  > Commands  F1 Keys", "\tFiles:report" }, answer(sources, "report"))
  helpers.equal({ "\t$ <on> Buffers   > Commands  F1 Keys", "\tBuffers:report" }, answer(sources, "$report"))
  helpers.equal({ "\t$ Buffers  > <on> Commands   F1 Keys", "\tCommands:" }, answer(sources, ">"))
end

tests["a source with its own window gets the text and leaves the rows as they are"] = function()
  local shown
  local symbols = { prefix = "#", label = "Project symbols", show = function(text)
    shown = text
  end }
  helpers.equal({ "\t# Project symbols  F1 Keys", "\tFiles:" }, answer({ source("", "Files"), symbols }, "#scene"))
  assert(vim.wait(1000, function()
    return shown ~= nil
  end))
  helpers.equal("scene", shown)
end

tests["rows chosen from an outdated list give way to the best row of the typed text"] = function()
  local names = source("", "Files")
  names.rows = function(text)
    return vim.tbl_map(function(row)
      return row .. "\tshown"
    end, vim.fn.matchfuzzy({ "one.lua", "two.lua", "tower.lua" }, text))
  end
  local session = new_session({ names, source(">", "Commands") })
  sessions.answer(session, ">")
  helpers.equal({ "two.lua\tshown" }, sessions.selected_rows(session, "two", { "\tCommands:" }))
  helpers.equal(names, session.source)
  helpers.equal({ "two.lua\tshown" }, sessions.selected_rows(session, "two", {}))
  helpers.equal({ "tower.lua\tshown" }, sessions.selected_rows(session, "t", { "tower.lua\tshown" }))
  helpers.equal({}, sessions.selected_rows(session, "nothing", { "two.lua\tshown" }))
end

tests["only lists that can change offer hidden and ignored files"] = function()
  local options = { cwd = "/", present = "" }
  helpers.equal({ "f7", "f8" }, vim.fn.sort(vim.tbl_keys(files.new(options).actions)))
  local fixed = files.new(vim.tbl_extend("error", options, { has_fixed_files = true }))
  helpers.equal({}, { fixed.actions, fixed.hints })
end

return tests
