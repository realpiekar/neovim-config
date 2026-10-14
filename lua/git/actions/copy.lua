local flows = require("git.flows")

local function copy(window, text, what)
  vim.fn.setreg("+", text)
  window:say("Copied " .. what)
end

return {
  copy_hash = {
    label = function(_, target)
      return target.items and "Copy Hashes" or "Copy Hash"
    end,
    key = "y",
    run = function(window, target)
      local hashes = flows.hashes_of(target)
      copy(window, table.concat(hashes, "\n"), #hashes == 1 and hashes[1]:sub(1, 8) or #hashes .. " hashes")
    end,
  },
  copy_path = {
    label = "Copy Path", key = "y",
    run = function(window, target)
      local path = target.path or target.item.path
      if target.kind == "file" or target.kind == "path" then
        path = window:shown_root() .. "/" .. path
      end
      copy(window, path, path)
    end,
  },
}
