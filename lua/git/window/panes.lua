local api = vim.api
local log = require("git.log")
local Pane = require("git.pane")
local M = {}

local wrapped = { wrap = true, linebreak = true, breakindent = true }

function M.create(window, title)
  window.tree = Pane.new(title, {
    selects = true, keeps_selection = true, first_key = "HEAD", options = { winfixwidth = true },
  })
  window.log = Pane.new(title, {
    selects = true, keeps_selection = true, selectable = true,
    row = function(_, index)
      return window.picture and log.chunks(window.picture, index)
    end,
  })
  window.files = Pane.new(title, { selects = true })
  window.info = Pane.new(title, { selectable = true, options = wrapped })
  window.editor = Pane.new(title, { selectable = true, options = wrapped })
  window.banner = Pane.new(title, {})
end

function M.columns(window)
  return { window.tree, window.log, window.files, window.info, window.editor }
end

function M.destroy(window)
  for _, pane in ipairs(M.columns(window)) do
    pane:destroy()
  end
  window.banner:destroy()
end

function M.current(window)
  local current = api.nvim_get_current_win()
  for _, pane in ipairs(M.columns(window)) do
    if pane.win == current then
      return pane
    end
  end
end

function M.mark_active(window)
  local current = api.nvim_get_current_win()
  for _, pane in ipairs(M.columns(window)) do
    if pane:visible() then
      pane:focus(pane.win == current)
    end
  end
end

function M.fix_sizes(window)
  for _, pane in ipairs({ window.files, window.info, window.editor }) do
    if pane:visible() then
      vim.wo[pane.win][0].winfixwidth = window.shape.details == "right"
      vim.wo[pane.win][0].winfixheight = window.shape.details == "below"
    end
  end
end

return M
