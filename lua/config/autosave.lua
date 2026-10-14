local api = vim.api
local temporary_files = require("config.temporary_files")
local M = {}

local handed_files = {}
local states = vim.defaulttable(function()
  return {}
end)

local function find_handed_files()
  for _, argument in ipairs(vim.fn.argv(-1)) do
    local file = vim.uv.fs_realpath(argument)
    if file then
      handed_files[file] = temporary_files.includes(file)
    end
  end
end

local function is_handed_over(buf)
  local filetype = vim.bo[buf].filetype
  return filetype == "gitcommit" or filetype == "gitrebase"
    or handed_files[vim.uv.fs_realpath(api.nvim_buf_get_name(buf))]
end

local function is_compressed(name)
  return vim.fn.exists("#gzip#BufWritePost#*." .. vim.fs.ext(name)) ~= 0
end

local function should_save(buf)
  local options, name = vim.bo[buf], api.nvim_buf_get_name(buf)
  if not options.modified or not options.modifiable or options.readonly or options.buftype ~= "" then
    return false
  end
  return name ~= "" and not name:find("^%a+:") and not is_handed_over(buf) and not is_compressed(name)
end

local function write(buf)
  local state = states[buf]
  if not state.new and not state.conflict then
    vim.cmd.checktime(buf)
  end
  if state.conflict then
    return state.conflict
  end
  vim.cmd("noautocmd silent lockmarks update")
  if vim.bo[buf].modified then
    return "some characters do not fit " .. vim.bo[buf].fileencoding
  end
  if state.new or not vim.bo[buf].endofline then
    state.new = nil
    api.nvim_exec_autocmds("BufWritePost", { group = "change_signs", buffer = buf, modeline = false })
  end
end

local function report(buf, problem)
  if problem and vim.fn.mode():find("[iR]") then
    return
  end
  if problem and problem ~= states[buf].problem then
    local text = vim.fs.basename(api.nvim_buf_get_name(buf)) .. " not saved: " .. problem
    vim.notify(require("text").fit(text, vim.o.columns - 12), vim.log.levels.WARN)
  end
  states[buf].problem = problem
end

local function save(buf)
  if not vim.g.autosave or not should_save(buf) or vim.fn.getcmdwintype() ~= "" then
    return
  end
  local ok, problem = pcall(api.nvim_buf_call, buf, function()
    return write(buf)
  end)
  if not ok then
    problem = problem:match("E%d+: ([^\n]*)") or problem
  end
  report(buf, problem)
end

local function save_other_diff_sides()
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    local buf = api.nvim_win_get_buf(win)
    if vim.wo[win].diff and buf ~= api.nvim_get_current_buf() then
      save(buf)
    end
  end
end

local function save_applied_diff_side(args)
  if args.data.buf ~= api.nvim_get_current_buf() then
    save(args.data.buf)
  end
end

local function handle_disk_change(args)
  if vim.g.autosave and should_save(args.buf) then
    states[args.buf].conflict = vim.v.fcs_reason == "deleted" and "deleted on disk. :w creates it again"
      or "changed on disk. :w! keeps yours, :e! loads it"
  else
    vim.v.fcs_choice = "ask"
  end
end

local function load_disk_version(args)
  local buf = args.buf
  if states[buf].conflict and not vim.bo[buf].modified and vim.uv.fs_stat(api.nvim_buf_get_name(buf)) then
    api.nvim_buf_call(buf, function()
      vim.cmd("silent! edit")
    end)
  end
end

local function reset_state(args)
  if args.event ~= "BufWritePost" or not vim.bo[args.buf].modified then
    states[args.buf] = { new = args.event == "BufNewFile" }
  end
end

local function toggle()
  vim.g.autosave = not vim.g.autosave
  vim.notify("Auto-save: " .. (vim.g.autosave and "ON" or "OFF"))
end

function M.setup()
  vim.g.autosave = true
  find_handed_files()
  api.nvim_create_autocmd({ "InsertLeave", "TextChanged", "FocusLost", "BufLeave" }, {
    nested = true,
    callback = function(args)
      save(args.buf)
    end,
  })
  api.nvim_create_autocmd("TextChanged", { nested = true, callback = load_disk_version })
  api.nvim_create_autocmd("DiffUpdated", { callback = vim.schedule_wrap(save_other_diff_sides) })
  api.nvim_create_autocmd("User", { pattern = "SplitDiffApplied", callback = save_applied_diff_side })
  api.nvim_create_autocmd("FileChangedShell", { callback = handle_disk_change })
  api.nvim_create_autocmd({ "BufReadPost", "BufNewFile", "BufWritePost", "BufFilePost" }, { callback = reset_state })
  api.nvim_create_user_command("AutoSaveToggle", toggle, {})
end

return M
