local helpers = require("helpers")
local indentation = require("ui.indentation")
local api = vim.api
local tests = {}

local code = { "local function sum(a, b)", "  if a then", "    return a + b", "  end", "end" }

local function buffer_with(lines, options)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  for name, value in pairs(options or {}) do
    vim.bo[buf][name] = value
  end
  return buf
end

local function step(lines, options)
  return indentation.step(buffer_with(lines, options))
end

tests["the step comes from the indentation of the file"] = function()
  helpers.equal(2, step(code, { shiftwidth = 4 }))
  helpers.equal(4, step({ "def sum(a):", "    if a:", "        return a" }, { shiftwidth = 2 }))
  helpers.equal(8, step({ "func sum() {", "\treturn", "}" }, { shiftwidth = 4, tabstop = 8 }))
end

tests["an aligned continuation does not change the step"] = function()
  helpers.equal(2, step({ "a", "  b(one,", "    two)", "  c", "          aligned", "d", "  e" }, { shiftwidth = 4 }))
end

tests["a file without indentation uses the configured step"] = function()
  helpers.equal(3, step({ "one", "", "two" }, { shiftwidth = 3 }))
  helpers.equal(6, step({ "one" }, { shiftwidth = 0, tabstop = 6 }))
end

tests["the configured step is followed when only the option changes"] = function()
  local buf = buffer_with({ "one" }, { shiftwidth = 4 })
  local before = indentation.step(buf)
  vim.bo[buf].shiftwidth = 2
  helpers.equal({ 4, 2 }, { before, indentation.step(buf) })
end

tests["tabs and spaces are found, blank lines and comment stars do not count"] = function()
  helpers.equal({ has_tabs = false, has_spaces = true, spaces_per_step = 2 }, indentation.of(buffer_with(code)))
  local found = indentation.of(buffer_with({ "func a() {", "\tb()", "}", "/*", " * text", " */", "    " }))
  helpers.equal({ true, false }, { found.has_tabs, found.has_spaces })
end

tests["an edit is noticed"] = function()
  local buf = buffer_with({ "a:", "  b" })
  local before = indentation.of(buf).has_tabs
  api.nvim_buf_set_lines(buf, 1, 2, false, { "\tb" })
  helpers.equal({ false, true }, { before, indentation.of(buf).has_tabs })
end

return tests
