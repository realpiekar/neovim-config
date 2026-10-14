local apply = require("replace.apply")
local plans = require("replace.plan")
local popup = require("popup")
local preview = require("replace.preview")
local query = require("ui.search.text.query")
local rename = require("replace.rename")
local report = require("replace.report")
local search = require("replace.search")
local structure = require("replace.search.structure")
local text_search = require("ui.search.text")
local time_slices = require("time_slices")
local words = require("text")

local M = {}

local widest_shown_text = 40
local running

local function apply_changes(steps)
  apply.start(steps, function(result)
    report.finished("Replaced", result, "To undo: <Space>sr, then Ctrl+Z")
  end)
end

local function find_changes(request)
  local result = search.run(request)
  result.plan = result.files and #result.files > 0 and plans.new(result.files) or nil
  return result
end

local function show_changes(request, result)
  if result.problem then
    report.warn(result.problem)
  end
  if result.plan then
    preview.open(result.plan, {
      folder = request.options.cwd, on_accept = apply_changes,
      title = words.shorten(request.options.query, widest_shown_text) .. " → "
        .. words.shorten(request.replacement, widest_shown_text),
    })
  elseif not result.problem then
    report.warn("Nothing to replace")
  end
  if result.left_out and #result.left_out > 0 then
    report.left_out("Some files will not be changed", result.left_out)
  end
end

local function start(request)
  if running then
    running.stop()
  end
  report.progress("Looking for changes…")
  running = time_slices.run(function()
    return find_changes(request)
  end, function(result)
    running = nil
    report.progress("")
    show_changes(request, result)
  end)
end

local function ask_for_replacement(request)
  local function with_line_breaks(typed)
    return (typed:gsub(query.line_break, "\n"))
  end
  popup.prompt({
    title = "Replace " .. words.shorten(request.options.query, widest_shown_text), label = "With", verb = "Preview",
    keeps_blanks = true,
    check = request.is_structural and function(typed)
      return structure.problem_in(request.options.query, with_line_breaks(typed))
    end,
    submit = function(typed)
      request.replacement = with_line_breaks(typed)
      start(request)
    end,
  })
end

local function replace_text(request)
  if request.options.query == "" then
    report.warn("Type the text to replace first")
  else
    ask_for_replacement(request)
  end
end

local function replace_structure(request)
  if vim.fn.executable(structure.program) == 0 then
    report.warn("Structural replace needs ast-grep, install it with `brew install ast-grep`")
    return
  end
  popup.prompt({
    title = "Structural Replace", label = "Code to replace, as in foo($A, $B)", verb = "Next",
    default = request.options.query,
    check = function(pattern)
      return pattern == "" and "Enter the code to replace" or nil
    end,
    submit = function(pattern)
      request.is_structural, request.options.query = true, pattern
      ask_for_replacement(request)
    end,
  })
end

function M.undo()
  apply.undo(function(result)
    report.finished("Took back", result)
  end)
end

function M.open()
  local keys = {
    { key = "enter", name = "replace", label = "Replace with…", run = replace_text },
    { key = "ctrl-s", name = "structural-replace", label = "Structural…", run = replace_structure },
  }
  if apply.can_undo() then
    table.insert(keys, { key = "ctrl-z", name = "undo-last-replace", label = "Undo last", run = M.undo })
  end
  text_search.open_for({ title = "Replace in Files", keys = keys })
end

function M.rename_local()
  rename.start(M.open)
end

return M
