local M = {}

function M.add(marks, from, to)
  if marks then
    for at = from, to do
      marks[at] = true
    end
  end
end

function M.merge(marks, others)
  if marks then
    for at in pairs(others) do
      marks[at] = true
    end
  end
end

return M
