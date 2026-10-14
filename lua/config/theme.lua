local theme_file = vim.fn.stdpath("state") .. "/theme"

local function apply_theme(mode)
  vim.cmd.colorscheme(mode == "dark" and "plain_dark" or "plain_light")
  vim.env.DELTA_FEATURES = "+theme-" .. mode
  vim.env.GLAMOUR_STYLE = mode
  vim.env.DFT_BACKGROUND = mode
end

local function saved_theme()
  local ok, lines = pcall(vim.fn.readfile, theme_file)
  return ok and lines[1] == "dark" and "dark" or "light"
end

local function toggle_theme()
  local mode = vim.o.background == "dark" and "light" or "dark"
  apply_theme(mode)
  vim.fn.writefile({ mode }, theme_file)
end

vim.keymap.set("n", "<leader>ub", toggle_theme, { desc = "Toggle Dark Theme" })
vim.env.DELTA_EXPERIMENTAL_MAX_LINE_DISTANCE_FOR_NAIVELY_PAIRED_LINES = "1.0"
apply_theme(saved_theme())
