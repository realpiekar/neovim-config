local file_text = require("ui.search.file_text")

local M = {}

local commands = {
  { "git", "diff", "--name-only", "--relative", "--diff-filter=d", "-z", "HEAD" },
  { "git", "ls-files", "--others", "--exclude-standard", "-z" },
}

local function ask_git(cwd)
  return table.concat(vim.tbl_map(function(command)
    return vim.system(command, { cwd = cwd }):wait().stdout or ""
  end, commands))
end

function M.files(cwd, saved_list)
  local list = file_text.read(saved_list)
  if not list then
    list = ask_git(cwd)
    file_text.write(saved_list, list)
  end
  return vim.split(list, "\0", { trimempty = true })
end

return M
