local process = require("git.changes.process")
local M = {}

local swapped = { ["\r"] = "\n", ["\n"] = "\r" }
local swap_line_ends = [[swap() { LC_ALL=C tr '\r\n' '\n\r' < "$1"; }; swap]]
local uncommitted_line = "\0\n"

local function reading_mac_lines(repo, path)
  local driver = process.git(repo.toplevel, { "check-attr", "-z", "diff", "--", path }):match("%z(%Z*)%z$")
  if driver == "set" or driver == "unset" then
    return
  end
  return { "-c", ("diff.%s.textconv=%s"):format(driver == "unspecified" and "default" or driver, swap_line_ends) }
end

function M.line(repo, path, text, offset, has_mac_lines)
  local config = has_mac_lines and reading_mac_lines(repo, path)
  if config and text ~= "" then
    text, offset = uncommitted_line .. text:gsub("[\r\n]", swapped), offset + #uncommitted_line
  end
  local lnum = select(2, text:sub(1, offset):gsub("\n", "")) + 1
  local ignored = repo.toplevel .. "/.git-blame-ignore-revs"
  local result = process.run(repo.toplevel, process.join(
    config or {},
    { "blame", "--contents", "-", "--porcelain", "-L", lnum .. "," .. lnum },
    vim.uv.fs_stat(ignored) and { "--ignore-revs-file", ignored } or {},
    { "--", path }
  ), { stdin = text })
  local out = result.stdout
  if result.code ~= 0 then
    if text ~= "" and process.run(repo.toplevel, { "rev-parse", "--verify", "--quiet", "HEAD" }).code == 0 then
      error(vim.trim(result.stderr), 0)
    end
    out = ("0"):rep(40)
  end
  local sha = out:match("^%x+")
  local committed = sha:find("[^0]") ~= nil
  return {
    sha = sha,
    abbrev = sha:sub(1, 8),
    author = committed and out:match("\nauthor ([^\n]*)") or "Not Committed Yet",
    time = tonumber(out:match("\nauthor%-time (%d+)")) or os.time(),
    tz = out:match("\nauthor%-tz (%S+)"),
    summary = out:match("\nsummary ([^\n]*)") or "",
    committed = committed,
  }
end

return M
