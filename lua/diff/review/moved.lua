local api = vim.api
local code_diff = require("diff.algorithm")
local git_changes = require("git.changes")
local regions = require("diff.review.regions")
local time_slices = require("time_slices")
local M = {}
local max_lines = 60000

local function count_changed_lines(entries)
  local total = 0
  for _, entry in ipairs(entries) do
    total = total + (entry.added or 0) + (entry.removed or 0)
  end
  return total
end

local function diff_arguments(panel)
  local args = {
    "--literal-pathspecs", "-c", "core.quotePath=false", "-c", "diff.autoRefreshIndex=false", "diff",
    "--no-ext-diff", "--no-textconv", "--no-color", "--no-relative", "--unified=5", "--histogram",
    "--ignore-all-space", "--find-renames", "--src-prefix=a/", "--dst-prefix=b/", panel.base,
  }
  args[#args + 1] = panel.target
  args[#args + 1] = "--"
  if panel.paths and #panel.paths > 0 then
    for _, entry in ipairs(panel.entries) do
      vim.list_extend(args, { entry.path, entry.oldpath })
    end
  end
  return args
end

local function untracked_regions(panel)
  local found = {}
  for _, entry in ipairs(panel.target and {} or panel.entries) do
    if entry.status:find("?", 1, true) and entry.added and entry.mode:sub(1, 3) == "100" then
      local ok, lines = pcall(vim.fn.readfile, panel.origin.folder .. "/" .. entry.path)
      found[#found + 1] = {
        old = {}, new = ok and lines or {}, new_path = entry.path, old_start = 0, new_start = 1,
      }
    end
  end
  return found
end

function M.scan(panel, done)
  local token = {}
  panel.review.scan = token
  local total = count_changed_lines(panel.entries)
  if not panel.origin.repo or not panel.base or total == 0 or total > max_lines then
    return done({})
  end
  local args = diff_arguments(panel)
  local function wanted()
    return panel.review.scan == token and api.nvim_buf_is_valid(panel.buf)
  end
  git_changes.start(function()
    local result = git_changes.run(panel.origin.folder, args)
    if not wanted() or result.code ~= 0 then
      return
    end
    local changed = vim.list_extend(regions.parse(result.stdout), untracked_regions(panel))
    time_slices.run(function()
      return code_diff.moved(changed, time_slices.pause)
    end, done, wanted)
  end)
end

return M
