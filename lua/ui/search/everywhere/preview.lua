local M = {}

function M.class(session)
  local base = require("fzf-lua.previewer.builtin").buffer_or_file
  local Previewer = base:extend()

  function Previewer:new(...)
    base.new(self, ...)
    return setmetatable(self, Previewer)
  end

  function Previewer:parse_entry(row)
    return session.source.preview and session.source.preview(row) or base.parse_entry(self, row)
  end

  return Previewer
end

return M
