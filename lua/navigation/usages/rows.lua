local content = require("symbols.build.content")
local time_slices = require("time_slices")

local M = {}

M.kinds = { "definition", "write", "read", "import", "text" }

local groups = { definition = "Function", write = "WarningMsg", read = "Normal", import = "Include", text = "Comment" }

function M.format()
  local utils = require("fzf-lua.utils")
  local path_color, line_color = utils.ansi_codes.magenta, utils.ansi_codes.green
  local prefixes, unsure_prefixes = {}, {}
  for _, kind in ipairs(M.kinds) do
    prefixes[kind] = utils.ansi_from_hl(groups[kind], ("%-10s"):format(kind)) .. utils.nbsp
    unsure_prefixes[kind] = utils.ansi_from_hl(groups[kind], ("%-9s?"):format(kind)) .. utils.nbsp
  end
  return function(path, usage)
    local text = usage.text:gsub("%c", " "):gsub(utils.nbsp, " ")
    local line = line_color(tostring(usage.row + 1))
    local prefix = (usage.is_unsure and unsure_prefixes or prefixes)[usage.kind]
    return ("%s%s:%s:%d: %s"):format(prefix, path_color(path), line, usage.column + 1, text)
  end
end

local function without_tests_first(files)
  local tests = {}
  local ordered = vim.tbl_filter(function(file)
    local is_test = content.is_test(file.path)
    table.insert(tests, is_test and file or nil)
    return not is_test
  end, files)
  return vim.list_extend(ordered, tests)
end

function M.arrange(files, hidden, format)
  local by_kind = vim.defaulttable()
  for _, file in ipairs(without_tests_first(files)) do
    for _, usage in ipairs(file.usages) do
      if not hidden[usage.kind] then
        table.insert(by_kind[usage.kind], format(file.path, usage))
        time_slices.pause()
      end
    end
  end
  local rows = {}
  for _, kind in ipairs(M.kinds) do
    vim.list_extend(rows, by_kind[kind])
  end
  return rows
end

function M.count(files)
  local counted = { total = 0, files = 0, unsure = 0 }
  for _, file in ipairs(files) do
    local before = counted.total
    for _, usage in ipairs(file.usages) do
      counted[usage.kind] = (counted[usage.kind] or 0) + 1
      counted.total = counted.total + (usage.kind == "definition" and 0 or 1)
      counted.unsure = counted.unsure + (usage.is_unsure and 1 or 0)
    end
    counted.files = counted.files + (counted.total > before and 1 or 0)
  end
  return counted
end

return M
