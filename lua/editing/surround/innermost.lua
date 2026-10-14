local range = require("editing.range")

return function(surroundings)
  local innermost
  for _, surrounding in ipairs(surroundings) do
    if not innermost or range.is_after(surrounding.open, innermost.open) then
      innermost = surrounding
    end
  end
  return innermost
end
