local git = require("config.git")
local big_file_mode = require("ui.big_file_mode")
local explorer = require("ui.explorer")
local indent_guides = require("ui.indent_guides")
local scratch = require("ui.scratch")
local start_screen = require("ui.start_screen")
local terminal = require("ui.terminal")

local function show_history(path)
  git.history(nil, path)
end

local function next_terminal()
  terminal.cycle(vim.v.count1)
end

local function previous_terminal()
  terminal.cycle(-vim.v.count1)
end

return {
  "folke/snacks.nvim",
  priority = 1000,
  lazy = false,
  opts = {
    bigfile = big_file_mode.config,
    dashboard = start_screen.config,
    indent = indent_guides.config,
    picker = {
      ui_select = false,
      layout = { preset = "vertical" },
      sources = { explorer = explorer.source(show_history), scratch = scratch.source },
      win = { list = { wo = { scrolloff = 0 } }, preview = { wo = { scrolloff = 0, sidescrolloff = 0 } } },
    },
    explorer = {},
    scratch = scratch.config,
    notifier = { enabled = false, margin = { top = 2, right = 1, bottom = 0 } },
    styles = {
      dashboard = start_screen.style,
      notification = { ft = "text", focusable = false },
    },
    terminal = {
      win = {
        keys = {
          term_normal = false,
          gf = false,
        },
      },
    },
  },
  config = function(_, opts)
    start_screen.setup()
    big_file_mode.setup()
    require("snacks").setup(opts)
    require("ui.explorer.files").setup()
    require("ui.explorer.view").setup()
  end,
  init = explorer.follow_current_file,
  keys = {
    { "<C-/>", terminal.toggle, mode = { "n", "t" }, desc = "Toggle Terminal" },
    { "<C-_>", "<C-/>", mode = { "n", "t" }, remap = true, desc = "which_key_ignore" },
    { "<C-;>", terminal.new, mode = { "n", "t" }, desc = "New Terminal" },
    { "<C-.>", next_terminal, mode = { "n", "t" }, desc = "Next Terminal" },
    { "<C-,>", previous_terminal, mode = { "n", "t" }, desc = "Previous Terminal" },
    { "<leader>tn", terminal.new, desc = "New Terminal" },
    { "<leader>ft", terminal.pick, desc = "Find Terminal" },
    { "<leader>.", scratch.toggle, desc = "Scratch File" },
    { "<leader>f.", scratch.pick, desc = "Find Scratch File" },
    { "]t", next_terminal, desc = "Next Terminal" },
    { "[t", previous_terminal, desc = "Previous Terminal" },
    { "<leader>e", explorer.open_file_list, desc = "File Explorer" },
  },
}
