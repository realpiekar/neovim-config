local config, data = vim.fn.stdpath("config"), vim.fn.stdpath("data")
local lazypath = data .. "/lazy/lazy.nvim"

local function install_lazy()
  local locked = vim.json.decode(vim.fn.readblob(config .. "/lazy-lock.json"))["lazy.nvim"].commit
  vim.fn.system({ "git", "clone", "--filter=blob:none", "--no-checkout", "https://github.com/folke/lazy.nvim.git", lazypath })
  vim.fn.system({ "git", "-C", lazypath, "checkout", "--quiet", locked })
end

if not vim.uv.fs_stat(lazypath) then
  install_lazy()
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup("plugins", {
  checker = { enabled = false },
  change_detection = { enabled = false },
  rocks = { enabled = false },
})
