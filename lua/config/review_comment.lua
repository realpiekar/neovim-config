local M = {}

local function comment_parts()
  local before, after = vim.bo.commentstring:match("^(.-)%%s(.*)$")
  return (before or "# ") .. "REVIEW: ", after or ""
end

local function insert_above(before, after)
  local indent = vim.api.nvim_get_current_line():match("^%s*")
  local row = vim.fn.line(".")
  vim.api.nvim_buf_set_lines(0, row - 1, row - 1, false, { indent .. before .. after })
  vim.api.nvim_win_set_cursor(0, { row, #indent + #before })
end

local function join_undo_with_first_character()
  return vim.api.nvim_create_autocmd("InsertCharPre", {
    callback = function()
      pcall(vim.cmd.undojoin)
      return true
    end,
  })
end

local function prepare_typing()
  local buf, indentkeys = vim.api.nvim_get_current_buf(), vim.bo.indentkeys
  vim.bo.indentkeys = ""
  local undo_join = join_undo_with_first_character()
  vim.api.nvim_create_autocmd("ModeChanged", {
    pattern = "i*:n",
    once = true,
    callback = function()
      vim.bo[buf].indentkeys = indentkeys
      pcall(vim.api.nvim_del_autocmd, undo_join)
    end,
  })
end

function M.insert()
  if not vim.bo.modifiable then
    vim.notify("Buffer is not modifiable", vim.log.levels.WARN)
    return
  end
  local before, after = comment_parts()
  insert_above(before, after)
  prepare_typing()
  vim.cmd(after == "" and "startinsert!" or "startinsert")
end

return M
