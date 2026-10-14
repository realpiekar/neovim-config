return {
  "folke/which-key.nvim",
  event = "VeryLazy",
  opts = {
    preset = "modern",
    delay = 200,
    win = { title_pos = "left" },
    spec = {
      {
        mode = { "n", "x" },
        { "<leader>f", group = "Files" },
        { "<leader>s", group = "Search" },
        { "<leader>g", group = "Git" },
        { "<leader>c", group = "Code" },
        { "<leader>t", group = "Terminal" },
        { "<leader>u", group = "Interface" },
        { "gs", group = "Surround" },
      },
      { "[q", desc = "Previous List Entry" },
      { "]q", desc = "Next List Entry" },
    },
  },
  keys = {
    { "<leader>?", function() require("which-key").show({ global = false }) end, desc = "Shortcuts of This Buffer" },
  },
}
