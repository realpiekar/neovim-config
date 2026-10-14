local big_files = require("big_files")

local api = vim.api
local M = {}

local directory = vim.fn.stdpath("data") .. "/scratch"
local default_filetype = "markdown"

function M.filetype(buf)
  local filetype = big_files.language(buf)
  return vim.bo[buf].buftype == "" and filetype ~= "" and filetype or default_filetype
end

function M.is_scratch(file)
  return vim.fs.dirname(file) == M.config.root
end

local function find_window()
  return vim.iter(api.nvim_tabpage_list_wins(0)):find(function(win)
    local file = api.nvim_buf_get_name(api.nvim_win_get_buf(win))
    return api.nvim_win_get_config(win).relative ~= "" and M.is_scratch(file)
  end)
end

function M.toggle()
  local shown = find_window()
  if shown then
    api.nvim_win_close(shown, false)
  else
    require("snacks").scratch({ ft = M.filetype(api.nvim_get_current_buf()) })
  end
end

function M.pick()
  require("snacks").picker.scratch()
end

M.config = {
  root = directory,
  filekey = { branch = false },
  win = { backdrop = false, title_pos = "left", footer_pos = "right" },
  win_by_ft = { lua = { keys = { source = false } } },
}

local function describe(item)
  local scratch = item.item
  local kind = scratch.count > 1 and scratch.ft .. " " .. scratch.count or scratch.ft
  return {
    { scratch.icon .. "  ", scratch.icon_hl },
    { ("%-16s"):format(kind) },
    { vim.fn.fnamemodify(scratch.cwd, ":~"), "SnacksPickerDir" },
  }
end

local function keep_written(item)
  item.text = item.item.ft .. " " .. item.item.cwd
  return vim.fn.getfsize(item.file) > 0
end

local function delete(picker, item)
  if vim.fn.bufexists(item.file) == 1 then
    api.nvim_buf_delete(vim.fn.bufnr(item.file), { force = true })
  end
  require("snacks.picker.source.scratch").actions.scratch_delete(picker, item)
end

M.source = {
  layout = { preset = "vertical", fullscreen = true },
  format = describe,
  transform = keep_written,
  actions = { scratch_delete = delete },
}

return M
