require("jit.opt").start("sizemcode=256", "maxmcode=16384", "maxtrace=8000")
local M = {}

M.hunks = require("diff.algorithm.hunks").find
M.moved = require("diff.algorithm.moved").find

function M.shared_start(one, two)
  local size = 0
  while size < math.min(#one, #two) and one:byte(size + 1) == two:byte(size + 1) do
    size = size + 1
  end
  return size
end

function M.space_runs(line)
  local runs, skipped = {}, 0
  for from, text in line:gmatch("()(%s+)") do
    runs[from - skipped] = { from = from - 1, text = text }
    skipped = skipped + #text
  end
  return runs
end

return M
