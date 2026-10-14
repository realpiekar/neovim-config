local on_mac = vim.fn.has("mac") == 1
local parser_builds = "installing and updating parsers (syntax colours, folds, symbols)"

local function same_everywhere(package)
  return { brew = package, apt = package, dnf = package, pacman = package }
end

local neovim = {
  name = "Neovim", least = "0.12", lost = "the whole config",
  packages = { brew = "neovim", dnf = "neovim", pacman = "neovim" }, page = "https://neovim.io/doc/install",
}

local compiler = {
  name = "C compiler", lost = parser_builds,
  commands = on_mac and { "xcode-select" } or { (vim.env.CC or ""):match("%S+") or "cc" },
  arguments = on_mac and { "-p" } or nil,
  install = on_mac and { brew = "xcode-select --install" } or nil,
  packages = { brew = "gcc", apt = "build-essential", dnf = "gcc", pacman = "gcc" }, page = "https://gcc.gnu.org",
}

local programs = {
  {
    name = "git", least = "2.31", lost = "installing plugins, diffs, change marks, blame and the Git window",
    packages = same_everywhere("git"), page = "https://git-scm.com/install",
  },
  {
    name = "fzf", least = "0.59", lost = "search windows for files, text and symbols",
    packages = same_everywhere("fzf"), page = "https://github.com/junegunn/fzf/releases",
  },
  {
    name = "ripgrep", commands = { "rg" }, least = "0.10", lost = "text search",
    packages = same_everywhere("ripgrep"), page = "https://github.com/BurntSushi/ripgrep/releases",
  },
  {
    name = "fd", commands = { "fd", "fdfind" }, least = "7.4", lost = "search in the file explorer",
    packages = { brew = "fd", apt = "fd-find", dnf = "fd-find", pacman = "fd" },
    page = "https://github.com/sharkdp/fd/releases",
  },
  {
    name = "tree-sitter", least = "0.26.1", lost = parser_builds,
    packages = { brew = "tree-sitter-cli", dnf = "tree-sitter-cli", pacman = "tree-sitter-cli" },
    page = "https://github.com/tree-sitter/tree-sitter/releases",
  },
  compiler,
  { name = "curl", lost = parser_builds, packages = same_everywhere("curl"), page = "https://curl.se/download.html" },
  { name = "tar", lost = parser_builds, packages = same_everywhere("tar"), page = "https://www.gnu.org/software/tar" },
}

local optional_programs = {
  {
    name = "prettier", lost = "formatting Markdown with <Space>cf",
    packages = { brew = "prettier", pacman = "prettier" }, page = "https://prettier.io/docs/install",
  },
  {
    name = "delta", lost = "colours of the code in the diffs of search windows",
    packages = same_everywhere("git-delta"), page = "https://github.com/dandavison/delta/releases",
  },
  {
    name = "bat", lost = "the colours of this editor in the diffs of search windows",
    install = { apt = "sudo apt install bat && mkdir -p ~/.local/bin && ln -sf /usr/bin/batcat ~/.local/bin/bat" },
    packages = { brew = "bat", dnf = "bat", pacman = "bat" }, page = "https://github.com/sharkdp/bat/releases",
  },
  {
    name = "ast-grep", lost = "structural replace in files (<Space>sr, then Ctrl+S)",
    packages = { brew = "ast-grep", pacman = "ast-grep" }, page = "https://github.com/ast-grep/ast-grep/releases",
  },
}

for _, program in ipairs(optional_programs) do
  program.optional = true
end

return { neovim = neovim, programs = programs, optional_programs = optional_programs }
