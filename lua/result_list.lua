local api, fn = vim.api, vim.fn
local M = {}

M.mark_all_unless_marked = "transform([ $FZF_SELECT_COUNT -gt 0 ] || echo select-all)"

local function lines_of(buf)
  if api.nvim_buf_is_loaded(buf) then
    return api.nvim_buf_get_lines(buf, 0, -1, false)
  end
  local ok, lines = pcall(fn.readfile, api.nvim_buf_get_name(buf))
  return ok and lines or {}
end

local function fill_missing_text()
  local items, lines = fn.getqflist(), {}
  for _, item in ipairs(items) do
    if vim.trim(item.text) == "" and item.bufnr > 0 then
      lines[item.bufnr] = lines[item.bufnr] or lines_of(item.bufnr)
      item.text = vim.trim(lines[item.bufnr][item.lnum] or "")
    end
  end
  fn.setqflist({}, "r", { items = items })
end

function M.keep(selected, opts)
  local rows = opts.kept_row and vim.tbl_map(opts.kept_row, selected) or selected
  require("fzf-lua.actions").file_sel_to_qf(rows, opts)
  fill_missing_text()
end

function M.keep_action(title)
  return {
    fn = function(selected, opts)
      M.keep(selected, opts)
      if title then
        fn.setqflist({}, "a", { title = title })
      end
    end,
    prefix = M.mark_all_unless_marked,
    desc = "to-quickfix",
  }
end

function M.open_or_keep(selected, opts)
  if #selected > 1 then
    M.keep(selected, opts)
  else
    require("fzf-lua.actions").file_edit(selected, opts)
  end
end

return M
