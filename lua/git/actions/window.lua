local filters = require("git.filters")

return {
  open_target = {
    label = "Open", direct = { "<CR>", "o" }, help = "Open: commit, file or worktree. On a branch: show only its commits",
    run = function(window)
      window:open_here()
    end,
  },
  context_menu = {
    label = "Menu", direct = { "m" }, help = "Menu for the selected line, the same as a right click",
    run = function(window)
      window:menu_here("cursor")
    end,
  },
  filter = {
    label = "Filter", direct = { "f" }, help = "Filter the log by text, branch, user, date or path",
    run = function(window)
      filters.open(window, "any", window.menu_at)
    end,
  },
  refresh = {
    label = "Refresh", key = "r", icon = "\u{f021}", direct = { "r" }, help = "Refresh",
    run = function(window)
      window:refresh()
    end,
  },
  tree_pane = {
    label = "Branches", icon = "\u{e725}", direct = { "b" }, help = "Show or hide branches and worktrees",
    run = function(window)
      window:toggle_pane("tree")
    end,
  },
  details_pane = {
    label = "Details", icon = "\u{f05a}", direct = { "d" }, help = "Show or hide the commit details",
    run = function(window)
      window:toggle_pane("details")
    end,
  },
  close = {
    label = "Close", direct = { "q" }, help = "Close the Git window",
    run = function(window)
      window:close()
    end,
  },
}
