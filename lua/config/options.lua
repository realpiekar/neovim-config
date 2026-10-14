local opt = vim.opt

vim.g.mapleader = " "
vim.g.maplocalleader = " "
vim.g.diff_ignore_whitespace = false

for _, language in ipairs({ "node", "perl", "python3", "ruby" }) do
  vim.g["loaded_" .. language .. "_provider"] = 0
end

opt.mouse = "a"
opt.shada:append("h")

opt.tabstop = 4
opt.shiftwidth = 4
opt.expandtab = true

opt.ignorecase = true
opt.smartcase = true
opt.hlsearch = true

opt.number = true
opt.signcolumn = "yes"
opt.cursorline = true
opt.ruler = false
opt.showcmd = false
opt.shortmess:append("S")
opt.smoothscroll = true
opt.scrolloff = 4
opt.sidescrolloff = 8
opt.splitkeep = "screen"
opt.tabline = "%!v:lua.require'ui.tab_bar'.render()"

opt.splitright = true
opt.splitbelow = true
opt.winminwidth = 0

opt.foldmethod = "expr"
opt.foldexpr = "v:lua.vim.treesitter.foldexpr()"
opt.foldlevel = 99
opt.foldtext = ""
opt.foldcolumn = "1"
opt.fillchars:append({ diff = "╱", foldopen = "▾", foldclose = "▸", foldsep = " ", foldinner = " " })

opt.diffopt:remove({ "inline:char", "linematch:40", "filler" })
opt.diffopt:append({ "algorithm:histogram", "inline:word", "followwrap", "foldcolumn:0", "hiddenoff" })

vim.filetype.add({
  extension = {
    hql = "sql",
    HQL = "sql",
    q = "sql",
    Q = "sql",
    conf = "hocon",
    hocon = "hocon",
  },
})
