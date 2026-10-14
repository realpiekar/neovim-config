local rows = require("navigation.usages.rows")
local time_slices = require("time_slices")

local rows_per_write = 500
local held_back_until_the_end = { import = true, text = true }

local Feed = {}
Feed.__index = Feed

local M = {}

function M.new(write)
  return setmetatable({ write = write, written = {}, files_sent = 0 }, Feed)
end

function Feed:send(files, hidden, on_sent)
  self.is_arranging = true
  self.arranging = time_slices.run(function()
    local chunk = {}
    for _, row in ipairs(rows.arrange(files, hidden, rows.format())) do
      table.insert(chunk, not self.written[row] and row or nil)
      self.written[row] = true
      if #chunk == rows_per_write then
        self.write(chunk)
        chunk = {}
        time_slices.pause()
      end
    end
    self.write(chunk)
  end, function()
    self.is_arranging = false
    if on_sent then
      on_sent()
    end
  end)
end

function Feed:send_new(files, hidden)
  local first = self.files_sent + 1
  if self.is_arranging or first > #files then
    return
  end
  self.files_sent = #files
  self:send(vim.list_slice(files, first), vim.tbl_extend("force", held_back_until_the_end, hidden))
end

function Feed:finish(files, hidden, on_finished)
  self:stop_arranging()
  self:send(files, hidden, function()
    self.write()
    on_finished()
  end)
end

function Feed:stop_arranging()
  if self.is_arranging then
    self.arranging.stop()
    self.is_arranging = false
  end
end

function Feed:close()
  self:stop_arranging()
  self.write()
end

return M
