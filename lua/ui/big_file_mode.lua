local big_files = require("big_files")
local diff_window = require("diff.window")
local words = require("text")

local api = vim.api
local M = {}

local longest_wrapped_line_bytes = 200000
local syntax_sync_lines = 200
local matchparen_timeout_ms = 10
local no_limit_of_average_line = math.huge
local without_regex_syntax = { markdown = true }

local light_options = { foldmethod = "manual", wrap = false }
local original_options = {}

local function original_values(buf, name)
  original_options[buf] = original_options[buf] or { foldmethod = {}, wrap = {} }
  return original_options[buf][name]
end

local function relax_window(buf, win, name)
  local options = diff_window.own_options(win)
  local value = options[name]
  if value ~= nil and value ~= light_options[name] then
    original_values(buf, name)[win] = value
    options[name] = light_options[name]
  end
end

local function relax_windows(buf, name)
  local original = original_values(buf, name)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    relax_window(buf, win, name)
    if original[win] == nil then
      original[win] = light_options[name]
    end
  end
end

local function original_value(buf, win, name)
  local original = original_values(buf, name)
  if original[win] ~= nil then
    return original[win]
  end
  return vim.iter(vim.tbl_values(original)):find(function(value)
    return value ~= light_options[name]
  end)
end

local function restore_windows(buf, name)
  local windows = vim.fn.win_findbuf(buf)
  for _, win in ipairs(windows) do
    local options, value = diff_window.own_options(win), original_value(buf, win, name)
    if value ~= nil and options[name] == light_options[name] then
      options[name] = value
    end
  end
  for _, win in ipairs(windows) do
    original_values(buf, name)[win] = nil
  end
end

local function passed_changes_of_mode(buf)
  local current = api.nvim_buf_call(buf, vim.fn.changenr)
  return #vim.tbl_filter(function(change)
    return change <= current
  end, vim.b[buf].changes_of_mode)
end

local function remember_change_of_mode(buf)
  local changes, current = vim.b[buf].changes_of_mode or {}, api.nvim_buf_call(buf, vim.fn.changenr)
  if not vim.list_contains(changes, current) then
    table.insert(changes, current)
  end
  vim.b[buf].changes_of_mode = changes
  vim.b[buf].passed_changes_of_mode = passed_changes_of_mode(buf)
end

local function leave(buf)
  restore_windows(buf, "foldmethod")
  restore_windows(buf, "wrap")
  if vim.b[buf].in_big_file_mode then
    remember_change_of_mode(buf)
  end
  for _, name in ipairs({
    "in_big_file_mode", "has_unwrappable_line", "matchparen_timeout", "matchparen_insert_timeout",
  }) do
    vim.b[buf][name] = nil
  end
end

local function leave_when_small(buf)
  if original_options[buf] and not big_files.is_big(buf) and not big_files.has_big_text(buf) then
    leave(buf)
  end
end

local function after_showing(args)
  if not big_files.is_big(args.buf) then
    leave_when_small(args.buf)
    return
  end
  local win = api.nvim_get_current_win()
  relax_window(args.buf, win, "foldmethod")
  if vim.b[args.buf].has_unwrappable_line then
    relax_window(args.buf, win, "wrap")
  end
end

local function before_reading(args)
  if big_files.is_big(args.buf) then
    api.nvim_buf_call(args.buf, function()
      vim.cmd("noautocmd setlocal filetype=")
    end)
  elseif vim.fn.getfsize(args.match) > big_files.max_bytes then
    relax_windows(args.buf, "foldmethod")
  end
end

local function after_reloading(args)
  if vim.b[args.buf].in_big_file_mode or big_files.is_too_big(args.buf) then
    api.nvim_buf_call(args.buf, function()
      vim.cmd("filetype detect")
    end)
  end
  leave_when_small(args.buf)
end

local function after_changing_text(args)
  local buf = args.buf
  local passed = vim.b[buf].changes_of_mode and passed_changes_of_mode(buf)
  if passed == vim.b[buf].passed_changes_of_mode then
    return
  end
  vim.b[buf].passed_changes_of_mode = passed
  local has_big_text = big_files.has_big_text(buf)
  if has_big_text and not big_files.is_big(buf) then
    vim.bo[buf].filetype = big_files.filetype
  elseif not has_big_text and big_files.is_big(buf) then
    vim.bo[buf].filetype = big_files.language(buf)
    leave(buf)
  end
end

local function color_with_regex_syntax(buf, syntax)
  if vim.b[buf].has_unwrappable_line or without_regex_syntax[syntax] then
    vim.bo[buf].syntax = ""
    return
  end
  vim.bo[buf].syntax = syntax
  api.nvim_buf_call(buf, function()
    vim.cmd("syntax sync maxlines=" .. syntax_sync_lines)
  end)
end

local function announce(buf)
  local name = vim.fs.basename(api.nvim_buf_get_name(buf))
  local notice = "Big file: " .. name .. " opens without folds, indent guides and full highlighting"
  vim.notify(words.fit(notice, vim.o.columns - 12))
end

local function detect_language(buf)
  local buffer_without_filetype = api.nvim_create_buf(false, true)
  local language = api.nvim_buf_call(buffer_without_filetype, function()
    return vim.filetype.match({ buf = buf })
  end)
  api.nvim_buf_delete(buffer_without_filetype, { force = true })
  return language or ""
end

local function prepare(detected)
  local buf = detected.buf
  local was_big, had_unwrappable_line = vim.b[buf].in_big_file_mode, vim.b[buf].has_unwrappable_line or false
  local has_unwrappable_line = big_files.has_line_over(buf, longest_wrapped_line_bytes)
  local language = detected.ft ~= "" and detected.ft or detect_language(buf)
  vim.b[buf].big_file_language = language
  vim.b[buf].in_big_file_mode = true
  vim.b[buf].has_unwrappable_line = has_unwrappable_line
  vim.b[buf].matchparen_timeout = matchparen_timeout_ms
  vim.b[buf].matchparen_insert_timeout = matchparen_timeout_ms
  if not was_big then
    relax_windows(buf, "foldmethod")
    remember_change_of_mode(buf)
  end
  if has_unwrappable_line ~= had_unwrappable_line then
    local change = has_unwrappable_line and relax_windows or restore_windows
    change(buf, "wrap")
  end
  vim.treesitter.stop(buf)
  vim.schedule(function()
    if api.nvim_buf_is_valid(buf) and big_files.is_big(buf) then
      color_with_regex_syntax(buf, language)
      if not was_big then
        announce(buf)
      end
    end
  end)
end

M.config = {
  notify = false,
  size = big_files.max_bytes,
  line_length = no_limit_of_average_line,
  setup = prepare,
}

function M.setup()
  vim.filetype.add({ pattern = { [".+"] = big_files.filetype_for_long_lines } })
  local group = api.nvim_create_augroup("big_file_mode", {})
  api.nvim_create_autocmd("BufReadPre", { group = group, callback = before_reading })
  api.nvim_create_autocmd("FileChangedShellPost", { group = group, nested = true, callback = after_reloading })
  api.nvim_create_autocmd("BufWinEnter", { group = group, callback = after_showing })
  api.nvim_create_autocmd("TextChanged", { group = group, nested = true, callback = after_changing_text })
  api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(args)
      original_options[args.buf] = nil
    end,
  })
end

return M
