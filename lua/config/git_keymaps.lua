local git = require("config.git")
local clipboard = require("diff.clipboard")
local comparison_tab = require("diff.comparison_tab")
local diff_window = require("diff.window")
local panel = require("diff.panel")
local registry = require("diff.registry")
local review = require("diff.review")
local selection = require("editing.selection")
local signs = require("diff.signs")
local split = require("diff.split")
local unified = require("diff.unified")

local function toggle_ignored_whitespace()
  vim.g.diff_ignore_whitespace = not vim.g.diff_ignore_whitespace
  diff_window.close_on_next_fold()
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    split.update(tab)
  end
  unified.refresh()
  signs.refresh()
  vim.notify("Diff ignore whitespace: " .. (vim.g.diff_ignore_whitespace and "ON" or "OFF"))
end

local function open_git_window()
  git.window().toggle()
end

local function open_commit_message()
  git.window().commit()
end

local function open_diff()
  local current = registry.current_panel()
  if not current or current.request.revision then
    git.review()
  end
end

local function diff_with_parent_branch()
  local parent = git.parent_branch()
  if not parent then
    return
  end
  local output, found = git.run("merge-base", parent, "HEAD")
  if not found then
    vim.notify("No merge base with " .. parent, vim.log.levels.ERROR)
    return
  end
  git.review(output[1], "Changes vs " .. parent)
end

local function diff_with_previous_commit()
  if not git.commit_exists("HEAD~1") then
    vim.notify("No previous commit", vim.log.levels.ERROR)
    return
  end
  git.review("HEAD~1", "Changes vs previous commit")
end

local function show_branch_commits()
  local parent = git.parent_branch()
  if not parent then
    return
  end
  local range = parent .. "..HEAD"
  if git.run("rev-list", "--count", range)[1] == "0" then
    vim.notify("No commits on top of " .. parent, vim.log.levels.WARN)
    return
  end
  git.history(range)
end

local function show_file_history()
  local path = git.buffer_file(0)
  if not path then
    vim.notify("No file to show history for", vim.log.levels.WARN)
    return
  end
  git.history(nil, path)
end

local function source_buffer()
  return vim.b.markdown_source or vim.api.nvim_get_current_buf()
end

local function show_selection_history()
  local buf, known = source_buffer(), git.buffer_file(0)
  local first, last = git.selected_source_lines()
  git.leave_visual_mode()
  if known then
    git.line_history(buf, first, last)
  else
    vim.notify("No file to show history for", vim.log.levels.WARN)
  end
end

local function compare_with_clipboard()
  if vim.bo.buftype ~= "" and not git.buffer_file(0) then
    vim.notify("No file to compare with the clipboard", vim.log.levels.WARN)
    return
  end
  clipboard.compare(source_buffer())
end

local function compare_selection_with_clipboard()
  local buf = source_buffer()
  local first, last = git.selected_source_lines()
  local in_preview = buf ~= vim.api.nvim_get_current_buf()
  local lines = in_preview and vim.api.nvim_buf_get_lines(buf, first - 1, last, false)
    or selection.text()
  git.leave_visual_mode()
  clipboard.compare(buf, { lines = lines, first = first, last = last })
end

local function typed_count()
  return vim.v.count > 0 and vim.v.count or ""
end

local function go_to_change(key, forward)
  return function()
    if not panel.next_change(forward) then
      vim.cmd("silent! normal! " .. vim.v.count1 .. key)
    end
  end
end

local function next_file()
  if not panel.next_file(vim.v.count1, true) then
    vim.cmd('execute "normal! ' .. vim.v.count1 .. '\\<C-i>"')
  end
end

local function previous_file()
  panel.next_file(-vim.v.count1, true)
end

local function copy_change(key, copy)
  return function()
    if split.side(vim.api.nvim_get_current_win()) then
      copy()
    else
      vim.api.nvim_feedkeys(typed_count() .. key, "n", false)
    end
  end
end

local function go_to_moved_code()
  if not panel.find() or not review.jump_moved() then
    vim.cmd("normal! " .. typed_count() .. "gm")
  end
end

vim.keymap.set("n", "<leader>gt", open_git_window, { desc = "Git Tree" })
vim.keymap.set("n", "<leader>gc", open_commit_message, { desc = "Git Commit" })
vim.keymap.set("n", "<leader>gh", show_file_history, { desc = "File History" })
vim.keymap.set("x", "<leader>gh", show_selection_history, { desc = "Selection History" })
vim.keymap.set("n", "<leader>gM", show_branch_commits, { desc = "Branch Commits" })

vim.keymap.set("n", "<leader>gv", open_diff, { desc = "Diff of Current Changes" })
vim.keymap.set("n", "<leader>gm", diff_with_parent_branch, { desc = "Diff with Parent Branch" })
vim.keymap.set("n", "<leader>gp", diff_with_previous_commit, { desc = "Diff with Previous Commit" })
vim.keymap.set("n", "<leader>gy", compare_with_clipboard, { desc = "Diff with Clipboard" })
vim.keymap.set("x", "<leader>gy", compare_selection_with_clipboard, { desc = "Diff with Clipboard" })

vim.keymap.set("n", "<leader>b", panel.toggle, { desc = "Toggle Diff File List" })
vim.keymap.set("n", "<leader>gu", comparison_tab.toggle_layout, { desc = "Toggle Unified Diff" })
vim.keymap.set("n", "<leader>ga", split.toggle_aligned, { desc = "Toggle Aligned Diff Sides" })
vim.keymap.set("n", "<leader>gw", toggle_ignored_whitespace, { desc = "Toggle Whitespace in Diff" })
vim.keymap.set("n", "<leader>gr", review.toggle_reviewed, { desc = "Toggle File Reviewed" })
vim.keymap.set("n", "<leader>gi", signs.preview, { desc = "Preview Hunk" })

vim.keymap.set("n", "]c", go_to_change("]c", true), { desc = "Next Change" })
vim.keymap.set("n", "[c", go_to_change("[c", false), { desc = "Previous Change" })
vim.keymap.set("n", "<Tab>", next_file, { desc = "Next Diff File" })
vim.keymap.set("n", "<S-Tab>", previous_file, { desc = "Previous Diff File" })
vim.keymap.set("n", "do", copy_change("do", split.obtain), { desc = "Take Change from Other Side" })
vim.keymap.set("n", "dp", copy_change("dp", split.put), { desc = "Copy Change to Other Side" })
vim.keymap.set("n", "gm", go_to_moved_code, { desc = "Other End of Moved Code" })
