local flows = require("git.flows")

return {
  show_stash = {
    label = "Show", key = "d",
    run = function(window, target)
      window:review_stash(target.item)
    end,
  },
  apply_stash = {
    label = "Apply", key = "a", enabled = flows.idle,
    run = function(window, target)
      flows.apply_stash(window, target.item)
    end,
  },
  pop_stash = {
    label = "Pop", key = "p", enabled = flows.idle,
    run = function(window, target)
      flows.pop_stash(window, target.item)
    end,
  },
  drop_stash = {
    label = "Drop…", key = "D",
    run = function(window, target)
      flows.drop_stash(window, target.item)
    end,
  },
}
