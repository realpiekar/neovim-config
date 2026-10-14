local editor = require("editor")
local helpers = require("helpers")
local replacing = require("replacing")
local resolve = require("navigation.resolve")
local sources = require("navigation.syntax.source")
local symbols = require("symbols")

local M = {}

vim.opt.rtp:append({ vim.fn.stdpath("data") .. "/site", vim.fn.stdpath("data") .. "/lazy/fzf-lua" })
vim.env.XDG_CACHE_HOME = vim.fn.tempname()

local marks = { ["‹"] = "\1", ["›"] = "\2", ["«"] = "\3", ["»"] = "\4" }
local nothing = "nothing"

local function read_sample(path, sample)
  local lines, places = {}, {}
  for mark, byte in pairs(marks) do
    sample = sample:gsub(mark, byte)
  end
  sample = sample:gsub("%s+$", "")
  for row, line in ipairs(vim.split(vim.text.indent(0, sample), "\n")) do
    local plain = ""
    for before, mark, text in (line .. "\1\2"):gmatch("([^\1-\4]*)([\1\3])([^\1-\4]*)[\2\4]") do
      local name, label = text:match("^([^:]*):?(.*)$")
      plain = plain .. before
      if name ~= "" then
        table.insert(places, {
          path = path, row = row - 1, column = #plain, name = name, label = label ~= "" and label or name, is_definition = mark == "\3",
        })
      end
      plain = plain .. name
    end
    lines[row] = plain
  end
  return lines, places
end

function M.project(files)
  local root, places = vim.fn.tempname(), {}
  vim.fn.mkdir(root .. "/.git", "p")
  for path, sample in pairs(files) do
    local lines, found = read_sample(path, sample)
    helpers.write(root .. "/" .. path, lines)
    vim.list_extend(places, found)
  end
  root = vim.uv.fs_realpath(root)
  editor.wait_for("index of the project", function()
    symbols.find("anything", { root = root })
    return symbols.status(root).complete
  end)
  return root, places
end

local function shown(place)
  return place and ("%s:%d:%d"):format(place.path, place.row + 1, place.column + 1) or nothing
end

function M.definitions_at(root, place)
  local source = assert(sources.of_file(root, place.path), "no parser for " .. place.path)
  local last = place.column + #place.name
  return resolve.definitions(root, source, source.root:named_descendant_for_range(place.row, place.column, place.row, last))
end

function M.with_lists(run)
  local lists = {}
  replacing.with_values(require("fzf-lua"), {
    fzf_exec = function(contents, opts)
      local list = { opts = opts, rows = {} }
      table.insert(lists, list)
      if opts.winopts.on_create then
        opts.winopts.on_create()
      end
      if type(contents) == "table" then
        list.rows, list.is_complete = contents, true
        return
      end
      contents(nil, function(rows)
        vim.list_extend(list.rows, rows or {})
        list.is_complete = rows == nil
      end)
    end,
  }, function()
    run(lists)
  end)
end

function M.shown_rows(list)
  editor.wait_for("end of the list", function()
    return list.is_complete
  end)
  return vim.tbl_map(function(row)
    local plain = row:gsub("\27%[[%d;]*m", ""):gsub(require("fzf-lua.utils").nbsp, " "):gsub("%s+", " ")
    return (plain:gsub("^(%S+ %??%s?[^:]+:%d+):%d+", "%1"))
  end, list.rows)
end

function M.check(files)
  local root, places = M.project(files)
  local expected, asked = {}, 0
  for _, place in ipairs(places) do
    expected[place.label] = place.is_definition and shown(place) or expected[place.label]
  end
  for _, place in ipairs(places) do
    if not place.is_definition then
      assert(expected[place.label] or place.label == nothing, "no definition is marked " .. place.label)
      local found = M.definitions_at(root, place)
      local answer = found.best[2] and ("%d equal places"):format(#found.best) or shown(found.best[1])
      helpers.equal(("%s from %s: %s"):format(place.name, shown(place), expected[place.label] or nothing),
        ("%s from %s: %s"):format(place.name, shown(place), answer))
      asked = asked + 1
    end
  end
  assert(asked > 0, "nothing is asked in the sample")
end

return M
