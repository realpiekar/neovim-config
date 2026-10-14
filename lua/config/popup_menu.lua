local panel = require("diff.panel")
local right_click = require("ui.right_click")
local signs = require("diff.signs")
local terminal_mouse = require("ui.terminal.mouse")

local items = {
  { label = "Go to Definition", command = "gd", needs = "file" },
  { label = "Find Usages", command = "grr", needs = "file" },
  { label = "Preview Hunk", command = "<Cmd>lua require('diff.signs').preview()<CR>", needs = "hunk" },
  { label = "Stage Hunk", command = "<Cmd>lua require('diff.signs').stage()<CR>", needs = "hunk" },
  { label = "Reset Hunk", command = "<Cmd>lua require('diff.signs').reset()<CR>", needs = "hunk" },
  { label = "Blame Line", command = "<Cmd>lua require('diff.signs').blame()<CR>", needs = "git" },
  { label = "Find Word in Files", command = "<Cmd>lua require('ui.search.text').grep_word()<CR>" },
  { label = "Copy Path", command = "<Cmd>let @+ = expand('%:p')<CR>", needs = "file" },
  { label = "Unified View", command = "<Space>gu", needs = "review" },
  { label = "File List", command = "<Space>b", needs = "review" },
  { label = "File Reviewed", command = "<Space>gr", needs = "review" },
  { label = "Moved Code", command = "gm", needs = "review" },
  { label = "Next Change", command = "]c", needs = "review" },
  { label = "Previous Change", command = "[c", needs = "review" },
  { label = "Git Tree", command = "<Space>gt" },
}

local text_items = {
  normal = {
    { label = "Paste", command = '"+gP', needs = "modifiable" },
    { label = "Select All", command = "ggVG" },
    { label = "Open in Web Browser", command = "gx", needs = "url" },
    { label = "Inspect", command = "<Cmd>Inspect<CR>" },
  },
  selection = {
    { label = "Cut", command = '"+x', needs = "modifiable" },
    { label = "Copy", command = '"+y' },
    { label = "Paste", command = '"+P', needs = "modifiable" },
    { label = "Delete", command = '"_x', needs = "modifiable" },
    { label = "Select All", command = "gg0oG$" },
  },
  terminal = {
    { label = "Paste", command = "<Cmd>startinsert | lua vim.api.nvim_paste(vim.fn.getreg('+'), true, -1)<CR>" },
    { label = "Select All", command = "ggVG" },
    { label = "Git Tree", command = "<Space>gt" },
  },
  typing = {
    { label = "Paste", command = "<C-r><C-o>+" },
    { label = "Select All", command = "<Esc>ggVG" },
  },
}

local function has_url()
  local found, urls = pcall(function()
    return require("vim.ui")._get_urls()
  end)
  return found and urls[1] ~= nil and vim.startswith(urls[1], "http")
end

local function entries(mode)
  local present = {
    hunk = signs.at_cursor(),
    git = vim.b.git_status ~= nil,
    file = vim.bo.buftype == "" and vim.fn.expand("%") ~= "",
    review = panel.find() ~= nil,
    modifiable = vim.bo.modifiable,
    url = has_url(),
  }
  local function is_available(item)
    return not item.needs or present[item.needs]
  end
  if mode == "i" then
    return text_items.typing
  elseif mode ~= "n" then
    return vim.tbl_filter(is_available, text_items.selection)
  elseif vim.bo.buftype == "terminal" then
    return text_items.terminal
  end
  local available = vim.tbl_filter(is_available, items)
  table.insert(available, "-")
  return vim.list_extend(available, vim.tbl_filter(is_available, text_items.normal))
end

right_click.setup(entries)
terminal_mouse.on_right_press = right_click.open_unless_program_takes_click
