local api = vim.api
local host = require("git.host")
local popup = require("popup")
local words = require("text")
local M = {}

local slow_ms = 150
local message_margin = 12
local sessions = {}

local Session = setmetatable({}, { __index = host })
Session.__index = Session

function Session:alive()
  return api.nvim_tabpage_is_valid(self.tab)
end

function Session:begin(kind, doing)
  self.running[kind] = true
  vim.defer_fn(function()
    if doing and self.running[kind] then
      api.nvim_echo({ { doing .. "…" } }, false, {})
    end
  end, slow_ms)
end

function Session:finish(kind)
  self.running[kind] = nil
  return true
end

function Session:say(text, link)
  if link and vim.v.exiting == vim.NIL then
    popup.dialog({ title = text, buttons = { { label = "OK" }, link } })
  else
    vim.notify(words.fit(text, vim.o.columns - message_margin))
  end
end

function Session:refresh()
  vim.cmd.checktime()
end

function Session:review(opts)
  self.git_window.open_review(opts)
end

function Session:toggle_branch_filter(branch)
  self.git_window.open(self.repo.root, nil, function(window)
    window:set_filter("branch", branch)
  end)
end

function M.load(repo, git_window, ready)
  local session = sessions[repo.root] or setmetatable({ running = {}, filter = {} }, Session)
  sessions[repo.root] = session
  repo:refs(function(refs, problem)
    if problem then
      return session:say(problem)
    end
    repo:quick_overview(function(worktrees, unlisted)
      session.repo, session.refs, session.worktrees = repo, refs, worktrees or {}
      session.git_window, session.explore, session.tab = git_window, git_window.explore, api.nvim_get_current_tabpage()
      if unlisted then
        session:say(unlisted)
      end
      ready(session)
    end)
  end)
end

return M
