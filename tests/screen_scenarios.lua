local function click(button, column, row)
  return ("\27[<%d;%d;%dM\27[<%d;%d;%dm"):format(button, column, row, button, column, row)
end

local linear = ":silent !git reset -q --hard HEAD~1<CR>"
local fake_clipboard = ":let g:clipboard={'name':'t','copy':{'+':'pbcopy','*':'pbcopy'},"
  .. "'paste':{'+':'pbpaste','*':'pbpaste'}}<CR>"
local copy_and_edit = fake_clipboard .. 'gg"+yG:%s/7, offset)/7, shift)/<CR>dd'

return {
  { name = "file", keys = { "", "]c", "<Space>gi" } },
  { name = "markdown", file = "docs/notes.md", keys = { "", "<Space>cm" } },
  { name = "diff_split", keys = { "<Space>gv", "<Tab>", "<Tab>", "]c", "<Space>ga", "do", "<Space>gr" } },
  { name = "diff_unified", keys = { "<Space>gv", "<Space>gu", "<Tab>", "<Tab>", "]c", "<Space>gw" } },
  { name = "diff_moved", keys = { "<Space>gv", "<Tab><Tab><Tab>", "33G", "gm", "gm" } },
  { name = "diff_panel", keys = { "<Space>gv", "<Space>e", "g?", "<Esc>", "jj<CR>", "<Space>b", "q" } },
  { name = "diff_commit", keys = { "<Space>gp", "<Tab>", "<Space>gu" } },
  { name = "line_history", keys = { "8GVj<Space>gh", "<CR>" } },
  { name = "clipboard_diff", keys = { copy_and_edit, "<Space>gy", "]c", "<Space>gu", "q" } },
  { name = "git_window", keys = { "<Space>gt", "jj", "G", "b", "d", "d", "g?" } },
  { name = "git_menu", keys = { "<Space>gt", "jj", "m", "j", "<Esc>", "t" } },
  { name = "git_filter", keys = { "<Space>gt", "f", "point", "<CR>" } },
  { name = "git_commit", keys = { "<Space>gc", "First line", "<Esc>", "<Tab>", "jj<Space>" } },
  { name = "git_edit_message", keys = { linear, "<Space>gt", "gg", "j", "m", "e", "<C-u>Better words ", "<C-s>" } },
  { name = "git_squash", keys = { linear, "<Space>gt", "gg", "j", "m", "s", "<C-s>" } },
  { name = "git_details", keys = { "<Space>gt", "jjj", "<CR>" } },
  { name = "explorer", keys = { "<Space>e", "jj", "l", "<C-l>" } },
  { name = "terminal", keys = { "<C-_>", "echo one<CR>", "<C-\\><C-n>", "<Space>tn", "<C-\\><C-n>", "[t" } },
  { name = "find_files", keys = { "<Space><Space>", "report", "<CR>" } },
  { name = "status_line", keys = { "Vjj", "<Esc>/total<CR>", "<Esc>:vsplit<CR>", "<C-w>h" } },
  {
    name = "status_line_labels",
    keys = { ":e ++ff=dos src/query.sql<CR>", ":help lua-guide<CR>", ":helpclose<CR>:vimgrep /total/ src/*.lua<CR>:copen<CR>" },
  },
  { name = "find_prefixes", keys = { "<Space><Space>", "$", "\127", "\27[19~", "\27OP" } },
  { name = "file_symbols", keys = { "<Space><Space>", "@", "inv", "<CR>" } },
  { name = "recent_files", keys = { ":e docs/notes.md<CR>", "<Space>fr", "<CR>", "<Space>fr", "<Esc>", "<Space>,", "<C-x>" } },
  { name = "grep", keys = { "<Space>/", "name", "<C-o>", "<C-u>offset -- lua", "<C-x>", "<C-g>", "<Esc>" } },
  { name = "grep_list", keys = { "<Space>/", "name", "<C-q>", "]q" } },
  { name = "review_comment", keys = { "3G", "<Space>cr", "look here", "<Esc>" } },
  { name = "todo", keys = { "3G", "<Space>cr", "look here", "<Esc>:silent w<CR>gg", "<Space>st", "look", "<CR>" } },
  { name = "indent_guides", keys = { "8G", "12G", "<Space>gv" } },
  { name = "symbols", keys = { "<Space>ss", "rendinv", "<CR>" } },
  { name = "branch_menu", keys = { click(0, 157, 45), "jj<CR>", "<Esc>" } },
  { name = "cursor_margin", keys = { ":%t$<CR>:%t$<CR>gg", "50j", click(0, 20, 2), "jjj" } },
  { name = "shortcut_menu", keys = { "<Space>", "g", "<Esc>", "<Space>s", "<Esc>", "]" } },
  { name = "theme_toggle", keys = { "<Space>ub", "<Space>gv" } },
  { name = "mouse_file", keys = { click(0, 2, 8), click(2, 20, 12), "<Esc>" } },
  { name = "mouse_git", keys = { "<Space>gt", click(0, 60, 6), click(0, 8, 9), click(2, 60, 5), "<Esc>", click(0, 50, 2) } },
  { name = "mouse_terminal", keys = { "<C-_>", "<C-\\><C-n>", click(0, 160, 45), click(0, 160, 45) } },
  { name = "editing", keys = { "gg\27[1;4B\27[1;4B", "<Space>cd", "gsaiw\"", "oprint(offset, [\"x<Esc>" } },
  { name = "definition", keys = { "/total<CR>nn", "gd", "<C-o>" } },
  { name = "usages", keys = { "/total<CR>", "grr", "<C-r>", "<CR>" } },
  { name = "definition_preview", keys = { "/offset<CR>nn", "K", "K", "<CR>" } },
  { name = "references", keys = { "/total<CR>", "<Esc>", "]]" } },
  { name = "command_history", keys = { ":echo 1<CR>", ":set number<CR>", "<Space>:" } },
  {
    name = "popup_select",
    keys = {
      ":lua vim.ui.select({'tabs','spaces'},{prompt='Indent with:'},print)<CR>",
      "<Esc>:lua vim.ui.select({'Yes','No'},{prompt='Delete the file?'},print)<CR>",
    },
  },
  {
    name = "popup_input",
    keys = { ":lua vim.ui.input({prompt='New name:',default='report.lua',completion='file'},print)<CR>" },
  },
  { name = "popup_long_list", keys = { ":lua vim.ui.select(vim.fn.range(1,40),{prompt='Number'},print)<CR>", "3" } },
  { name = "explorer_questions", keys = { "<Space>e", "a", "<Esc>", "r", "<Esc>", "d" } },
  { name = "terminal_questions", keys = { "<C-_>", "sleep 500<CR>", "<C-\\><C-n>:qa<CR>", "<Esc>" } },
  { name = "replace", keys = { "gg/offset<CR>:noh<CR>", "<Space>sr", "<CR>", "label<CR>", "x", "X", "<C-s>" } },
  {
    name = "replace_left_out",
    keys = {
      ":silent !chmod 444 src/new_name.lua<CR>gg/offset<CR>:noh<CR>", "<Space>sr", "<CR>", "label<CR>", "<CR>", "<C-s>",
    },
  },
  { name = "rename", keys = { "gg/total<CR>:noh<CR>", "grn", "sum<CR>", "u" } },
}
