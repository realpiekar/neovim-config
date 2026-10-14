local branch_bar = require("ui.branch_bar")
local git = require("config.git")
local popup_queue = require("popup.queue")
local terminal = require("ui.terminal")

function branch_bar.open_menu(root)
  vim.cmd.stopinsert()
  require("git.branch_menu").open(root, git.window())
end

popup_queue.on_all_closed = terminal.resume
branch_bar.setup()
