return {
  "folke/flash.nvim",
  event = "VeryLazy",
  opts = {},
  keys = {
    { "s", mode = { "n", "x", "o" }, function() require("flash").jump() end, desc = "Jump to Text" },
    { "S", mode = { "n", "x", "o" }, function() require("flash").treesitter() end, desc = "Select Syntax Node" },
    { "r", mode = "o", function() require("flash").remote() end, desc = "Act on Distant Text" },
    { "R", mode = { "o", "x" }, function() require("flash").treesitter_search() end, desc = "Search and Select Syntax Node" },
    { "<c-s>", mode = "c", function() require("flash").toggle() end, desc = "Toggle Jump Labels" },
  },
}
