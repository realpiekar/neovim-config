local process = require("git.changes.process")
local words = require("text")
local M = {}

function M.read_file(path)
  local file = io.open(path, "rb")
  local text = file and file:read("*a")
  if file then
    file:close()
  end
  return text
end

function M.has_filter(repo, path)
  local out = process.git(repo.toplevel, { "check-attr", "-z", "filter", "ident", "working-tree-encoding", "--", path })
  for value in out:gmatch("%Z*%z%Z*%z(%Z*)%z") do
    if value ~= "unspecified" and value ~= "unset" then
      return true
    end
  end
  return false
end

function M.as_checked_out(repo, path, object, text)
  if M.has_filter(repo, path) then
    return process.git(repo.toplevel, { "cat-file", "--filters", "--path=" .. path, object })
  end
  local disk = words.only_lf(text) and M.read_file(repo.toplevel .. "/" .. path)
  return disk and words.only_crlf(disk) and text:gsub("\n", "\r\n") or text
end

function M.show(repo, revision, path)
  local object = revision .. ":" .. path
  local result = process.run(repo.toplevel, { "cat-file", "blob", object })
  if result.code == 0 then
    return result.stdout
  elseif process.run(repo.toplevel, { "cat-file", "-t", object }).stdout == "blob\n" then
    error(vim.trim(result.stderr), 0)
  end
end

function M.staged_renames(repo)
  local out = process.run(repo.toplevel, {
    "diff-index", "--cached", "--name-status", "-z", "--find-renames", "--diff-filter=R", "HEAD",
  }).stdout
  local renames = {}
  for old, new in out:gmatch("R%d+%z(%Z*)%z(%Z*)%z") do
    renames[#renames + 1] = { old = old, new = new }
  end
  return renames
end

function M.head_text(repo, path)
  local source = path
  local text = M.show(repo, "HEAD", source)
  if not text then
    for _, rename in ipairs(M.staged_renames(repo)) do
      if rename.new == path then
        source = rename.old
        text = M.show(repo, "HEAD", source)
      end
    end
  end
  return text and M.as_checked_out(repo, path, "HEAD:" .. source, text) or nil
end

return M
