return {
  "nvim-treesitter/nvim-treesitter",
  lazy = false,
  build = ":TSUpdate",
  opts = {
    languages = {
      "bash", "go", "hocon", "javascript", "python", "rust", "scala", "sql", "swift", "tsx", "typescript",
    },
  },
  config = function(_, opts)
    require("nvim-treesitter").setup({ install_dir = vim.fn.stdpath("data") .. "/site" })
    require("nvim-treesitter").install(opts.languages)
    vim.api.nvim_create_autocmd("FileType", {
      callback = function(args)
        pcall(vim.treesitter.start, args.buf)
      end,
    })
  end,
}
