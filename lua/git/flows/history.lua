local names = require("git.flows.names")
local runner = require("git.flows.runner")
local popup = require("popup")
local words = require("text")
local M = {}

function M.reset(window, target)
  local branch, hash = names.current(window), target.item.hash
  local function mode(name, label, danger)
    return {
      label = label, danger = danger,
      action = function()
        runner.perform(window, "reset", {
          target = hash, mode = name, current = window.refs.head.branch, expected = window.refs.head.hash,
        }, {
          question = "Reset " .. branch .. " and lose this work?", verb = "Reset",
          doing = "Resetting " .. branch, failed = "The reset did not work",
          done = function(result)
            return ("%s is now at %s, it was at %s"):format(branch, hash:sub(1, 8), result.previous:sub(1, 8))
          end,
        })
      end,
    }
  end
  popup.dialog({
    title = ("Reset %s to %s"):format(words.shorten(branch, 40), hash:sub(1, 8)),
    text = {
      target.item.subject, "",
      "Soft    keeps your files, the difference is staged",
      "Mixed   keeps your files, the difference is not staged",
      "Hard    makes your files the same as in this commit",
    },
    buttons = { { label = "Cancel" }, mode("soft", "Soft"), mode("mixed", "Mixed"), mode("hard", "Hard", true) },
  })
end

local function replay(window, target, kind, texts)
  local hashes = names.hashes_of(target)
  runner.act(window, kind, { hashes = hashes, current = window.refs.head.branch }, {
    doing = texts.doing, failed = texts.failed,
    done = function(result)
      local count = #hashes - result.skipped
      return count == 0 and texts.nothing or texts.done .. " " .. words.plural(count, "commit")
    end,
  })
end

function M.cherry_pick(window, target)
  replay(window, target, "cherry_pick", {
    doing = "Cherry-picking", done = "Cherry-picked", failed = "The cherry-pick did not work",
    nothing = "Nothing to cherry-pick, the changes are there already",
  })
end

function M.revert(window, target)
  replay(window, target, "revert", {
    doing = "Reverting", done = "Reverted", failed = "The revert did not work",
    nothing = "Nothing to revert, the changes are not there",
  })
end

return M
