local api, fn, uv = vim.api, vim.fn, vim.uv
local actions = require("git.actions")
local M = {}

local function worktree_of(host, dir)
  local best
  for _, worktree in ipairs(host.worktrees) do
    if (dir == worktree.path or vim.startswith(dir, worktree.path .. "/")) and (not best or #worktree.path > #best) then
      best = worktree.path
    end
  end
  return best
end

local function is_review(tab)
  return vim.iter(api.nvim_tabpage_list_wins(tab)):any(function(win)
    return vim.bo[api.nvim_win_get_buf(win)].filetype == "change-list"
  end)
end

local function tab_in(host, path)
  for _, tab in ipairs(api.nvim_list_tabpages()) do
    local dir = uv.fs_realpath(fn.getcwd(-1, api.nvim_tabpage_get_number(tab)))
    if not vim.t[tab].git_window and not is_review(tab) and dir and worktree_of(host, dir) == path then
      return tab
    end
  end
end

local function say_missing(host, path)
  host:say("The folder " .. vim.fs.basename(path) .. " is missing", actions.enabled("prune", host) and {
    label = "Prune Missing",
    action = function()
      actions.run("prune", host)
    end,
  } or nil)
end

function M.open_worktree(host, path)
  if not uv.fs_stat(path) then
    return say_missing(host, path)
  end
  local tab = tab_in(host, path)
  if tab then
    return api.nvim_set_current_tabpage(tab)
  end
  vim.cmd.tabnew()
  vim.cmd.tcd(fn.fnameescape(path))
  host.explore(path)
end

return M
