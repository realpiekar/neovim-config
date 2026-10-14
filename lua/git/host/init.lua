local api = vim.api
local conflicts = require("git.host.conflicts")
local worktree_tabs = require("git.host.worktree_tabs")
local M = {
  open_worktree = worktree_tabs.open_worktree,
  open_conflicts = conflicts.open_conflicts,
  with_conflicts = conflicts.with_conflicts,
}

function M.here(host)
  for _, worktree in ipairs(host.worktrees) do
    if worktree.current then
      return worktree
    end
  end
  local root = host.repo.root
  return { path = root, name = vim.fs.basename(root), current = true, hash = host.refs.head.hash }
end

function M.return_after(host, tab)
  api.nvim_create_autocmd("TabClosed", {
    callback = function()
      if api.nvim_tabpage_is_valid(tab) then
        return
      end
      if host:alive() then
        api.nvim_set_current_tabpage(host.tab)
      end
      return true
    end,
  })
end

function M.review_range(host, base, tip, title, file)
  host:review({ revision = base:sub(1, 10) .. ".." .. tip:sub(1, 10), title = title, file = file })
end

function M.compare(host, base, tip, title)
  host.repo:merge_base(base, tip, function(shared)
    if host:alive() then
      host:review_range(shared or base, tip, title)
    end
  end)
end

return M
