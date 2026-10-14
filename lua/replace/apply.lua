local document = require("replace.document")
local edits_of = require("replace.edits")
local time_slices = require("time_slices")

local M = {}

local last_steps

local function take(step, buffers)
  local read, problem = document.read(step.place, buffers)
  if not read then
    return problem
  elseif read.text ~= step.expected then
    return "changed in the meantime"
  end
  local inverse = {
    path = step.path, place = step.place, edits = edits_of.inverse(step.expected, step.edits),
    expected = edits_of.apply(step.expected, step.edits),
  }
  problem = document.change(read, step.edits)
  if problem and not read.buf then
    return problem
  end
  return nil, inverse, { is_unsaved = read.has_unsaved_text or problem ~= nil }
end

local function run(steps)
  local result = { changes = 0, files = 0, unsaved = {}, left_out = {}, inverse = {} }
  local buffers = document.open_buffers()
  for _, step in ipairs(steps) do
    if time_slices.pause() then
      buffers = document.open_buffers()
    end
    local problem, inverse, state = take(step, buffers)
    if problem then
      table.insert(result.left_out, { path = step.path, reason = problem })
    else
      result.files, result.changes = result.files + 1, result.changes + #step.edits
      table.insert(result.inverse, inverse)
      if state.is_unsaved then
        table.insert(result.unsaved, step.path)
      end
    end
  end
  return result
end

function M.start(steps, done)
  time_slices.run(function()
    return run(steps)
  end, function(result)
    last_steps = #result.inverse > 0 and result.inverse or last_steps
    done(result)
  end)
end

function M.can_undo()
  return last_steps ~= nil
end

function M.undo(done)
  local steps = last_steps
  last_steps = nil
  time_slices.run(function()
    return run(steps)
  end, done)
end

return M
