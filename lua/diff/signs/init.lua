local api = vim.api
local comparison = require("diff.signs.comparison")
local marks = require("diff.signs.marks")
local repo_watcher = require("git.repo_watcher")
local tracked_buffer = require("diff.signs.tracked_buffer")
local hunks = require("diff.signs.hunks")
local preview = require("diff.signs.preview")
local blame = require("diff.signs.blame")

local M = {
  preview = preview.show,
  blame = blame.show,
  sign_at = marks.sign_at,
  changed = repo_watcher.check_root,
  refresh = tracked_buffer.compare_again,
}

local function repeatable(action)
  return function()
    M.repeat_action = action
    vim.go.operatorfunc = "v:lua.require'diff.signs'.repeat_action"
    vim.cmd("normal! g@l")
  end
end

M.stage = repeatable(hunks.stage)
M.reset = repeatable(hunks.reset)

function M.at_cursor()
  local state = tracked_buffer.current()
  return state and comparison.group_at(state.unstaged, api.nvim_win_get_cursor(0)[1]) ~= nil or false
end

function M.setup()
  local group = api.nvim_create_augroup("change_signs", {})
  if vim.fn.executable("git") == 0 then
    return
  end
  api.nvim_create_autocmd({ "BufReadPost", "FileType", "BufWinEnter", "BufWritePost", "BufFilePost" }, {
    group = group,
    callback = function(args)
      local options = vim.bo[args.buf]
      if args.event == "BufFilePost" then
        tracked_buffer.detach(args.buf)
      elseif args.event == "BufWritePost" then
        options.endofline = options.endofline or options.fixendofline and not options.binary
        tracked_buffer.update(args.buf)
      end
      tracked_buffer.attach_soon(args.buf)
    end,
  })
  api.nvim_create_autocmd("OptionSet", {
    group = group,
    pattern = { "fileformat", "fileencoding", "bomb", "endofline", "fixendofline" },
    callback = function()
      tracked_buffer.update_options(api.nvim_get_current_buf())
    end,
  })
  for _, buf in ipairs(api.nvim_list_bufs()) do
    tracked_buffer.attach_soon(buf)
  end
end

return M
