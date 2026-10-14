local function pick(name)
  return function()
    require("fzf-lua")[name]()
  end
end

local function files(open)
  return function()
    require("ui.search.everywhere")[open]()
  end
end

return {
  "ibhagwan/fzf-lua",
  cmd = "FzfLua",
  opts = {
    fzf_colors = true,
    winopts = { fullscreen = true, title_pos = "left", preview = { layout = "vertical", title_pos = "left" } },
    previewers = {
      git_diff = { pager = "delta --width=$FZF_PREVIEW_COLUMNS" },
    },
    grep = { hidden = true },
    command_history = { fzf_colors = true },
    search_history = { fzf_colors = true },
    highlights = { fzf_colors = true },
  },
  config = function(_, opts)
    require("fzf-lua").setup(vim.tbl_deep_extend("force", opts, require("ui.search.keys").options()))
    require("ui.search.fzf_process").setup()
    require("ui.search.help").setup()
    require("ui.search.history").setup()
    require("ui.search.open").setup()
    require("ui.search.shortcuts").setup()
    require("ui.search.colors").setup()
    require("ui.search.preview").setup()
  end,
  keys = {
    { "<leader><space>", files("open"), desc = "Find Files" },
    { "<leader>ff", files("open"), desc = "Find Files" },
    { "<leader>fg", files("open_tracked"), desc = "Find Git Files" },
    { "<leader>fr", files("open_recent"), desc = "Recent Files" },
    { "<leader>fc", files("open_config"), desc = "Find Config File" },
    { "<leader>,", files("open_buffers"), desc = "Open Files" },
    { "<leader>:", pick("command_history"), desc = "Command History" },
    { "<leader>/", function() require("ui.search.text").live_grep() end, desc = "Find in Files" },
    { "<leader>/", function() require("ui.search.text").grep_selection() end, desc = "Find Selection in Files", mode = "x" },
    { "<leader>sw", function() require("ui.search.text").grep_word() end, desc = "Find Word in Files" },
    { "<leader>sw", function() require("ui.search.text").grep_selection() end, desc = "Find Selection in Files", mode = "x" },
    { "<leader>st", function() require("ui.todo").open() end, desc = "TODO and REVIEW Comments" },
    { "<leader>sb", function() require("ui.search.text").this_file() end, desc = "Find in This File" },
    { "<leader>sB", function() require("ui.search.text").open_files() end, desc = "Find in Open Files" },
    { "<leader>sp", pick("builtin"), desc = "All Search Windows" },
    { "<leader>sR", pick("resume"), desc = "Reopen Last Search" },
    { "<leader>gL", pick("git_blame"), desc = "Git Blame" },
    { "<leader>sh", pick("helptags"), desc = "Help Pages" },
    { "<leader>ss", function() require("symbols").picker() end, desc = "Project Symbols" },
    { "<leader>sk", pick("keymaps"), desc = "Shortcuts" },
  },
}
