local api = vim.api
local git_dir = require("git.git_dir")
local label = require("ui.branch_bar.label")
local repo_watcher = require("git.repo_watcher")
local terminal = require("ui.terminal")
local M = { open_menu = function() end }

local repo
local head = {}

function M.item(columns)
  local text = label.text(head, columns)
  return text and { text = " " .. text .. " ", click = "v:lua.require'ui.branch_bar'.click" }
end

function M.root()
  return repo and repo.toplevel
end

function M.click(_, _, button)
  terminal.on_release(function()
    if button == "l" and repo then
      M.open_menu(repo.toplevel)
    else
      terminal.resume()
    end
  end)
end

local redraw_soon = vim.schedule_wrap(function()
  vim.cmd.redrawstatus({ bang = true })
end)

local function set_head(fresh)
  if not vim.deep_equal(fresh, head) then
    head = fresh
    redraw_soon()
  end
end

local function ask_git_for_head(asked)
  require("git.repo").open(asked.toplevel, function(found)
    if found then
      found:head(function(answer)
        if repo == asked then
          set_head(answer or {})
        end
      end)
    end
  end)
end

local function refresh_head()
  local found = repo and git_dir.head(repo.gitdir) or {}
  if found.in_reftable then
    ask_git_for_head(repo)
  else
    set_head(found)
  end
end

local on_repo_change = vim.schedule_wrap(refresh_head)

local function follow(found)
  local before = repo
  if (before and before.gitdir) == (found and found.gitdir) then
    return
  end
  repo = found
  if found then
    repo_watcher.watch(found, "branch_bar", on_repo_change)
  end
  if before then
    repo_watcher.unwatch(before.gitdir, "branch_bar")
  end
end

local function window_under_popup()
  return vim.fn.win_gettype() == "popup" and vim.fn.win_getid(vim.fn.winnr("#")) or 0
end

local function current_path()
  local buf = api.nvim_win_get_buf(window_under_popup())
  buf = vim.b[buf].markdown_source or buf
  local name = api.nvim_buf_get_name(buf)
  if vim.b[buf].repo_root then
    return vim.b[buf].repo_root
  elseif vim.bo[buf].buftype == "" and name ~= "" then
    return vim.uv.fs_realpath(name) or name
  end
  return vim.fn.getcwd()
end

function M.update()
  local path = current_path()
  follow(path ~= "" and git_dir.repo_of(path) or nil)
  refresh_head()
end

function M.setup()
  api.nvim_create_autocmd({ "VimEnter", "BufEnter", "BufFilePost", "DirChanged", "FocusGained" }, {
    group = api.nvim_create_augroup("branch_bar", {}),
    callback = M.update,
  })
end

return M
