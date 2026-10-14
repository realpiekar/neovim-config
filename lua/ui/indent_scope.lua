local fn = vim.fn
local M = {}

local ends_blocks_without_keywords = {}
for _, filetype in ipairs({
  "c", "coffee", "cpp", "cs", "fsharp", "gdscript", "go", "haskell", "java", "javascript", "javascriptreact", "kotlin",
  "nim", "python", "rust", "scala", "swift", "typescript", "typescriptreact", "yaml", "zig",
}) do
  ends_blocks_without_keywords[filetype] = true
end
local closing_text = { "^%s*[%]%)}>]", "^%s*<?/[%a>]", "^%s*end%s+%a" }

local function closes_block(line)
  local text = fn.getline(line)
  return vim.iter(closing_text):any(function(pattern)
    return text:find(pattern) ~= nil
  end)
end

local function indent_behind_block(line)
  local above, below = fn.indent(fn.prevnonblank(line - 1)), fn.indent(fn.nextnonblank(line + 1))
  local line_with_text = fn.nextnonblank(line)
  local indent = line == line_with_text and fn.indent(line) or math.max(fn.indent(line), below)
  return above > indent and below <= indent and not closes_block(line_with_text) and indent or nil
end

function M.leave_ended_blocks()
  local scopes = require("snacks.scope").IdentScope
  local find = scopes.find
  function scopes:find(options)
    local line = options.pos[1]
    local indent = ends_blocks_without_keywords[vim.bo.filetype] and indent_behind_block(line)
    if not indent then
      return find(self, options)
    elseif indent == 0 then
      return nil
    end
    return self:new({
      buf = options.buf, indent = indent,
      from = self._expand(line, indent, true), to = self._expand(line, indent, false),
    }, options)
  end
end

return M
