local api = vim.api
local git = require("git.changes")
local comparison = require("diff.signs.comparison")
local file_text = require("diff.signs.file_text")
local tracked_buffer = require("diff.signs.tracked_buffer")
local old_side, new_side = comparison.old_side, comparison.new_side
local first_line = require("diff.hunks").first_line
local M = {}

local function text_after_staging(change)
  if change.staged then
    return comparison.replace(change.new, change.old, change.group, new_side, old_side)
  end
  return comparison.replace(change.old, change.new, change.group, old_side, new_side)
end

function M.stage()
  local state, lnum = tracked_buffer.current(), api.nvim_win_get_cursor(0)[1]
  if not state then
    return vim.notify("No hunk to stage", vim.log.levels.WARN)
  end
  tracked_buffer.run(state, function()
    if not tracked_buffer.reload(state) then
      return
    end
    local change = comparison.change_at(state, lnum)
    if not change then
      return vim.notify("No hunk to stage", vim.log.levels.WARN)
    end
    local bytes = file_text.to_bytes(text_after_staging(change), file_text.format_of(state.buf))
    if not git.stage_text(state.repo, state.path, bytes, state.index_entry) then
      vim.notify("The index has changed, try again", vim.log.levels.WARN)
    end
    tracked_buffer.reload(state)
  end)
end

local function put_back(state, group)
  local options, index, count = vim.bo[state.buf], state.index, #state.buffer.lines
  local first = first_line(group, new_side)
  local after = first + group[4]
  if after > count and index.eol ~= state.buffer.eol then
    options.endofline, options.fixendofline = index.eol, index.eol and options.fixendofline
  end
  if first == 1 and not index.bom then
    options.bomb = false
  end
  local lines = comparison.lines_of(index, group, old_side)
  for row, line in ipairs(index.mixed and lines or {}) do
    lines[row] = line:gsub("\r$", "")
  end
  api.nvim_buf_set_lines(state.buf, first - 1, count == 0 and -1 or after - 1, false, lines)
end

function M.reset()
  local state = tracked_buffer.current()
  if state then
    tracked_buffer.compute(state)
  end
  local group = state and comparison.group_at(state.unstaged, api.nvim_win_get_cursor(0)[1])
  if not group then
    return vim.notify("No hunk to reset", vim.log.levels.WARN)
  elseif not vim.bo.modifiable then
    return vim.notify("Buffer is not modifiable", vim.log.levels.WARN)
  elseif (state.index.ending == "\r") ~= (state.buffer.ending == "\r") then
    return vim.notify("Save the file first, its line ends have changed", vim.log.levels.WARN)
  end
  put_back(state, group)
end

return M
