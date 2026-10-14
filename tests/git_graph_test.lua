local graph = require("git.graph")
local helpers = require("helpers")
local time_slices = require("time_slices")
local tests = {}

local function long_history(count)
  local commits = {}
  for index = 1, count do
    local parents = index < count and { "c" .. index + 1 } or {}
    if index % 10 == 1 and index + 5 <= count then
      parents[2] = "c" .. index + 5
    end
    commits[index] = { hash = "c" .. index, parents = parents }
  end
  return commits
end

local function lay_out_in_turns(commits, edges, pauses_in_turn)
  local pause, pauses, turns = time_slices.pause, 0, 0
  time_slices.pause = function()
    pauses = pauses + 1
    if pauses % pauses_in_turn == 0 then
      coroutine.yield()
    end
  end
  local thread = coroutine.create(function()
    return graph.layout(commits, { edges = edges, first = { "c1" }, head = "c1" })
  end)
  local ok, layout
  repeat
    turns = turns + 1
    ok, layout = coroutine.resume(thread)
  until not ok or coroutine.status(thread) == "dead"
  time_slices.pause = pause
  assert(ok, layout)
  return layout, turns
end

for name, edges in pairs({ ["with edges"] = true, ["without edges"] = false }) do
  tests["a long history " .. name .. " is laid out in many short turns"] = function()
    local commits = long_history(2000)
    local whole = graph.layout(commits, { edges = edges, first = { "c1" }, head = "c1" })
    local layout, turns = lay_out_in_turns(commits, edges, 100)
    assert(turns > #commits / 100, "only " .. turns .. " turns")
    helpers.equal(whole, layout)
  end
end

return tests
