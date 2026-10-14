local missing_mode = require("git.objects").missing_mode
local M = {}

function M.mode(entry, side)
  return side == "base" and entry.old_mode or entry.mode
end

function M.exists(entry, side)
  return M.mode(entry, side) ~= missing_mode
end

function M.is_staged(entry)
  return entry.status:match("^%S $") ~= nil
end

function M.kind(entry, committed)
  if entry.status:find("?", 1, true) then
    return "?"
  elseif committed then
    return entry.status:match("^[ACDMR]") or "M"
  elseif entry.oldpath then
    return "R"
  elseif not M.exists(entry, "base") then
    return "A"
  end
  return M.exists(entry, "target") and "M" or "D"
end

function M.same_sides(a, b)
  return a.path == b.path and a.oldpath == b.oldpath and a.old_mode == b.old_mode
    and (not M.exists(a, "base") or a.old_oid == b.old_oid)
    and a.mode:sub(1, 3) == b.mode:sub(1, 3) and (a.added == nil) == (b.added == nil)
end

return M
