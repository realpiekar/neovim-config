local places = require("ui.references.places")
local M = {}

local keys = { next = "]]", previous = "[[" }
local filetypes_with_own_jumps = { "go", "php", "python", "ruby", "rust", "sql", "vim" }

local function jump(step, no_more)
  return function()
    local found, index = places.at_cursor()
    local target = index and found[index + step]
    if target then
      vim.cmd("normal! m'")
      vim.api.nvim_win_set_cursor(0, { target.row + 1, target.column })
      vim.cmd("normal! zv")
    elseif index then
      vim.notify(no_more)
    end
  end
end

local function drop_own_jumps(args)
  vim.schedule(function()
    for _, key in pairs(keys) do
      pcall(vim.keymap.del, "n", key, { buffer = args.buf })
    end
  end)
end

function M.setup(group)
  vim.keymap.set("n", keys.next, jump(1, "This is the last reference"), { desc = "Next Reference" })
  vim.keymap.set("n", keys.previous, jump(-1, "This is the first reference"), { desc = "Previous Reference" })
  vim.api.nvim_create_autocmd("FileType", {
    group = group, pattern = filetypes_with_own_jumps, callback = drop_own_jumps,
  })
end

return M
