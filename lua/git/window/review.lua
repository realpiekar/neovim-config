local api, fn = vim.api, vim.fn
local M = {}

function M.review(window, opts)
  local win = api.nvim_get_current_win()
  vim.cmd.lcd(fn.fnameescape(opts.dir or window.repo.root))
  window.open_review(opts, function()
    if api.nvim_win_is_valid(win) then
      api.nvim_win_call(win, function()
        vim.cmd.tcd(fn.fnameescape(window.repo.root))
      end)
    end
    local tab = api.nvim_get_current_tabpage()
    if tab ~= window.tab then
      window:return_after(tab)
    end
  end)
end

function M.review_stash(window, stash, file)
  window:review_range(stash.parent, stash.hash, "Stash: " .. stash.message, file)
end

function M.review_shown(window, file)
  local target = window.details.target
  if target.kind == "changes" then
    M.review(window, { dir = target.item.path, file = file.path })
  elseif target.kind == "commit" then
    M.review(window, { commit = target.item.hash, file = file.path })
  elseif file.untracked then
    M.review(window, { commit = window.details.stash.parents[3], title = "Stash: " .. target.item.message, file = file.path })
  else
    M.review_stash(window, target.item, file.path)
  end
end

return M
