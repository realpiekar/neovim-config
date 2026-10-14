local function full_path(window, target)
  return window:shown_root() .. "/" .. target.item.path
end

return {
  file_diff = {
    label = "Show Diff", key = "d",
    run = function(window, target)
      window:review_shown(target.item)
    end,
  },
  open_file = {
    label = "Open File", key = "o",
    enabled = function(window, target)
      return vim.uv.fs_stat(full_path(window, target)) ~= nil
    end,
    run = function(window, target)
      vim.cmd.tabedit(vim.fn.fnameescape(full_path(window, target)))
    end,
  },
  path_history = {
    label = "Show History", key = "h",
    run = function(window, target)
      window:set_filter("path", target.path or target.item.path)
    end,
  },
}
