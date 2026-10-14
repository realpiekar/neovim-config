local names = require("git.flows.names")
local runner = require("git.flows.runner")
local M = {}

local function apply(window, stash, kind, done)
  runner.perform(window, kind, { hash = stash.hash }, {
    doing = "Applying the stash", failed = "Cannot apply the stash",
    done = function()
      return done
    end,
  })
end

function M.apply_stash(window, stash)
  apply(window, stash, "stash_apply", "Applied the stash, it is still in the list")
end

function M.pop_stash(window, stash)
  apply(window, stash, "stash_pop", "Applied the stash and removed it")
end

function M.drop_stash(window, stash)
  runner.perform(window, "stash_drop", { hash = stash.hash }, {
    always_ask = true, question = "Drop the stash " .. names.quoted(stash.message) .. "?", verb = "Drop",
    failed = "Cannot drop the stash",
    done = function(result)
      return "Dropped the stash, it was " .. result.hash:sub(1, 8)
    end,
  })
end

return M
