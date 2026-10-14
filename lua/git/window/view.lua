local api = vim.api
local bars = require("git.window.bars")
local details = require("git.details")
local draft = require("git.window.draft")
local file_list = require("git.file_list")
local tree = require("git.tree")
local M = {}

function M.render_bars(window)
  if not window.log:visible() then
    return
  end
  window.log:set_bar("winbar", bars.log(window))
  window.log:set_bar("statusline", bars.status(window))
  window.tree:set_bar("winbar", bars.tree(window))
  window.files:set_bar("winbar", bars.files(window))
  for _, pane in ipairs({ window.tree, window.files, window.info }) do
    pane:set_bar("statusline", bars.empty)
  end
  window.editor:set_bar("winbar", bars.message_title(window))
  window.editor:set_bar("statusline", bars.message_buttons(window))
end

function M.render_tree(window)
  if window.tree:visible() and window.data then
    local branch = window.filter.branch
    window.tree:set_rows(tree.build(window.refs, window.worktrees, window.folds, window.tree:width(), branch and branch.ref))
  end
end

local function info_rows(window)
  local current = window.details
  if current.commit then
    local labels = window.picture and window.picture.labels[current.commit.hash]
    return details.commit(current.commit, labels, window.all_branches, window.info:width())
  elseif current.stash then
    return details.stash(current.stash, current.target.item)
  end
  return details.changes(current.target.item)
end

function M.render_info(window)
  if window.info:visible() then
    window.info:set_rows(info_rows(window))
  end
end

local function file_rows(window)
  local files, width = window.details.files, window.files:width()
  local rows
  if draft.choosing(window) then
    rows = file_list.choices(files, width, window.folds, function(chosen)
      return draft.check_state(window, chosen)
    end)
  else
    rows = file_list.rows(files, width, window.folds)
  end
  return #rows > 0 and rows or { { { " No files changed", "GitWindowMuted" } } }
end

function M.render_details(window)
  local current = window.details
  if not current or not window.files:visible() then
    return
  end
  if current.note then
    window.files:set_rows({ { { " " .. current.note, "GitWindowMuted" } } })
    window.info:set_rows({})
    return
  end
  window.files:set_rows(file_rows(window))
  M.render_info(window)
end

local function open_banner(window)
  if not window.banner:visible() then
    window.banner:open({ split = "above", win = window.log.win, height = 1 })
    vim.wo[window.banner.win][0].winfixheight = true
    api.nvim_win_set_height(window.banner.win, 1)
  end
end

function M.render_banner(window)
  local here = window:here()
  local conflicts = here.changes and here.changes.conflicts or 0
  if not here.operation and conflicts == 0 then
    return window.banner:close()
  end
  open_banner(window)
  window.banner:set_rows({ bars.banner(window.banner:width(), here, conflicts) })
  window.banner:set_bar("statusline", bars.banner_buttons(window))
end

return M
