local api = vim.api
local big_files = require("big_files")
local temporary_files = require("config.temporary_files")
local M = { directory = vim.fs.joinpath(vim.fn.stdpath("state"), "undo") }

local largest_history_bytes = 10 * 1024 * 1024
local longest_name_bytes = 255
local kept_days = 90
local cleaning_delay_ms = 5000
local secret_names = {
  "^%.env%.", "%.env$", "%.pem$", "%.key$", "^id_%w+$", "^%.netrc$", "^%.pgpass$", "^credentials$",
}

local function is_larger(file, limit_bytes)
  local found = vim.uv.fs_stat(file)
  return found ~= nil and found.size > limit_bytes
end

local function has_long_history_name(file)
  return #vim.fs.basename(vim.fn.undofile(file)) > longest_name_bytes
end

local function may_hold_secrets(file)
  local name = vim.fs.basename(file)
  return vim.iter(secret_names):any(function(pattern)
    return name:find(pattern) ~= nil
  end)
end

local function keeps_history(buf)
  local file = api.nvim_buf_get_name(buf)
  if file == "" or vim.bo[buf].buftype ~= "" or vim.b[buf].history_too_long or is_larger(file, big_files.max_bytes) then
    return false
  end
  return not temporary_files.includes(file) and not has_long_history_name(file) and not may_hold_secrets(file)
end

local function drop_oversized_history(args)
  local history = vim.bo[args.buf].undofile and vim.fn.undofile(api.nvim_buf_get_name(args.buf))
  if history and is_larger(history, largest_history_bytes) then
    vim.b[args.buf].history_too_long = true
    vim.bo[args.buf].undofile = false
    vim.uv.fs_unlink(history)
  end
end

function M.remove_old(directory)
  return vim.system({
    "find", directory, "-maxdepth", "1", "-type", "f", "-name", "%*", "-mtime", "+" .. kept_days, "-delete",
  })
end

function M.setup()
  vim.o.undodir = M.directory .. "//"
  local group = api.nvim_create_augroup("undo_history", {})
  api.nvim_create_autocmd({ "BufReadPre", "BufNewFile", "BufFilePost", "BufWritePre" }, {
    group = group,
    callback = function(args)
      vim.bo[args.buf].undofile = keeps_history(args.buf)
    end,
  })
  api.nvim_create_autocmd({ "BufWritePost", "FileChangedShellPost" }, { group = group, callback = drop_oversized_history })
  api.nvim_create_autocmd("VimEnter", {
    group = group,
    callback = function()
      vim.defer_fn(function()
        M.remove_old(M.directory)
      end, cleaning_delay_ms)
    end,
  })
end

return M
