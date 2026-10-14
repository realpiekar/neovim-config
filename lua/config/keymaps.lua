local git = require("config.git")
local review_comment = require("config.review_comment")
local selection = require("editing.selection")

local language_server_shortcuts = {
  n = { "gra", "gri", "grt", "grx", "gO", "]d", "[d", "]D", "[D", "<C-w>d", "<C-w><C-d>" },
  x = { "gra" }, i = { "<C-s>" }, s = { "<C-s>" },
}

local function whole_word(pattern)
  return vim.fn.match(pattern, "^\\k\\@!.") == 0 and pattern or "\\<" .. pattern .. "\\>"
end

local function search_word(key, direction)
  return function()
    local word = vim.fn.expand("<cword>")
    if word == "" then
      return key
    end
    return direction .. "\\C" .. whole_word(vim.fn.escape(word, "\\.*$^~[" .. direction)) .. "\r"
  end
end

local function replaced_pattern()
  if vim.fn.mode() == "n" then
    local found, word = pcall(vim.fn.expand, "<cword>")
    return found and word ~= "" and whole_word(vim.fn.escape(word, "\\/")) or nil
  end
  return (vim.fn.escape(table.concat(selection.text(), "\n"), "\\/"):gsub("\t", "\\t"):gsub("\r", "\\r"):gsub("\n", "\\n"))
end

local function start_replacing()
  local pattern = replaced_pattern()
  if not pattern then
    vim.schedule(function()
      vim.notify("No word to replace", vim.log.levels.WARN)
    end)
    return ""
  end
  return vim.keycode("<Esc>") .. ":%s/\\V\\C" .. pattern .. "//g" .. vim.keycode("<Left><Left>")
end

local function copy_code_reference()
  local path = git.buffer_file(0)
  if not path then
    vim.notify("No file to reference", vim.log.levels.WARN)
    return
  end
  local first, last = git.selected_source_lines()
  git.leave_visual_mode()
  local reference = path .. ":" .. first .. (last > first and "-" .. last or "")
  vim.fn.setreg("+", reference)
  vim.notify("Copied " .. reference)
end

local function leave_explorer(explorer, direction)
  local root = explorer.layout.root.win
  local target = vim.api.nvim_win_call(root, function()
    return vim.fn.win_getid(vim.fn.winnr(direction))
  end)
  if target ~= root then
    vim.api.nvim_set_current_win(target)
  end
end

local function go_to_window(direction)
  return function()
    local explorer = require("ui.explorer").current_picker()
    if direction == "l" or not explorer or not explorer:is_focused() then
      vim.cmd.wincmd(direction)
    else
      leave_explorer(explorer, direction)
    end
  end
end

local function leave_terminal(key, direction)
  return function()
    if vim.bo.filetype == "fzf" or vim.api.nvim_win_get_config(0).relative ~= "" then
      return key
    end
    return "<C-\\><C-n><C-w>" .. direction
  end
end

for mode, keys in pairs(language_server_shortcuts) do
  for _, key in ipairs(keys) do
    pcall(vim.keymap.del, mode, key)
  end
end
vim.keymap.set("i", "<C-s>", "<Nop>")
vim.keymap.set("n", "*", search_word("*", "/"), { expr = true, desc = "Search Word Forward" })
vim.keymap.set("n", "#", search_word("#", "?"), { expr = true, desc = "Search Word Backward" })
vim.keymap.set("n", "<Esc>", "<Cmd>nohlsearch<CR><Esc>", { desc = "Clear Search Highlight" })
vim.keymap.set({ "n", "x" }, "<leader>cR", start_replacing,
  { expr = true, replace_keycodes = false, desc = "Replace in This File" })
vim.keymap.set({ "n", "x" }, "<leader>sr", function() require("replace").open() end, { desc = "Replace in Files" })
vim.keymap.set("n", "grn", function() require("replace").rename_local() end, { desc = "Rename Local Variable" })
vim.keymap.set("n", "<leader>cr", review_comment.insert, { desc = "Review Comment" })
vim.keymap.set({ "n", "x" }, "<leader>cy", copy_code_reference, { desc = "Copy Code Reference" })
for direction, desc in pairs({ h = "Left Window", j = "Window Below", k = "Window Above", l = "Right Window" }) do
  local key = "<C-" .. direction .. ">"
  vim.keymap.set("n", key, go_to_window(direction), { desc = desc })
  vim.keymap.set("t", key, leave_terminal(key, direction), { expr = true, desc = desc })
end
vim.keymap.set("t", "<C-Space>", "<C-\\><C-n>", { desc = "Terminal Normal Mode" })
