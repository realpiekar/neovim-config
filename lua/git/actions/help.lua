local words = require("text")
local M = {}

local listed_actions = {
  "open_target", "context_menu", "repository_menu", "filter", "tree_pane", "details_pane", "refresh", "close", "help",
  "commit_files", "toggle_file", "amend",
}

local function key_line(keys, text)
  return words.pad(keys, 14) .. text
end

function M.lines(actions)
  local lines = {}
  for _, id in ipairs(listed_actions) do
    local keys = table.concat(actions[id].direct, "  "):gsub("<CR>", "Enter")
    lines[#lines + 1] = key_line(keys, actions[id].help)
  end
  return vim.list_extend(lines, {
    key_line("Ctrl+S", "Commit, while you write the message"),
    "",
    key_line("Tab", "Next column, Shift+Tab goes back"),
    key_line("h  l", "In the log: child and parent commit. In a tree: fold and unfold"),
    key_line("V", "Select several commits, the same as dragging the mouse, then m"),
    key_line("/", "Search in the text on the screen, n and N repeat"),
    key_line("Ctrl+h j k l", "Move between the parts of the window"),
    "",
    "Mouse: click selects, double click opens, right click shows the menu.",
  })
end

return M
