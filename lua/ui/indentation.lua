local api = vim.api
local M = {}

local sampled_lines = 500
local narrowest_step = 2

local function count_steps(lines)
  local counts, previous = {}, 0
  for _, line in ipairs(lines) do
    local spaces = line:match("^( *)%S")
    if spaces then
      local step = #spaces - previous
      counts[step] = (counts[step] or 0) + 1
      previous = #spaces
    end
  end
  return counts
end

local function most_common_step(lines)
  local found, times = nil, 0
  for step, count in vim.spairs(count_steps(lines)) do
    if step >= narrowest_step and count > times then
      found, times = step, count
    end
  end
  return found
end

local function any_match(lines, pattern)
  return vim.iter(lines):any(function(line)
    return line:find(pattern) ~= nil
  end)
end

function M.detect(buf)
  local lines = api.nvim_buf_get_lines(buf, 0, sampled_lines, false)
  return {
    has_tabs = any_match(lines, "^\t"),
    has_spaces = any_match(lines, "^  +%S"),
    spaces_per_step = most_common_step(lines),
  }
end

function M.of(buf)
  local tick = api.nvim_buf_get_changedtick(buf)
  local known = vim.b[buf].indentation
  if not known or known.tick ~= tick then
    known = { tick = tick, found = M.detect(buf) }
    vim.b[buf].indentation = known
  end
  return known.found
end

function M.step(buf)
  local found, options = M.of(buf), vim.bo[buf]
  local configured = options.shiftwidth > 0 and options.shiftwidth or options.tabstop
  return found.has_tabs and options.tabstop or found.spaces_per_step or configured
end

return M
