local api, fn = vim.api, vim.fn
local buffer_names = require("ui.buffer_names")
local path = require("ui.status_line.path")
local scratch = require("ui.scratch")
local words = require("text")
local M = {}

local without_text = { ["change-list"] = "Changed files", snacks_dashboard = "", snacks_layout_box = "Explorer" }

local function list_name(win)
  local kind = fn.getwininfo(win)[1].loclist == 1 and "Location list" or "Quickfix"
  local title = vim.w[win].quickfix_title or ""
  return title == "" and kind or kind .. ": " .. title:gsub("^:%s*", "")
end

local function special_name(win, buf)
  if vim.bo[buf].buftype == "quickfix" then
    return list_name(win)
  elseif fn.win_gettype(win) == "command" then
    return "Command line"
  end
  return buffer_names.special(buf)
end

local function file_name(buf, note)
  local options, file = vim.bo[buf], api.nvim_buf_get_name(buf)
  local is_file = options.buftype == ""
  if file == "" then
    return { name = is_file and "Untitled" or "", is_modified = is_file and options.modified }
  elseif scratch.is_scratch(file) then
    return { name = "Scratch file" }
  end
  local directory, name = path.in_project(file)
  local is_locked = is_file and (options.readonly or not options.modifiable)
  return { directory = directory, name = name, is_modified = options.modified, note = note or is_locked and "read-only" }
end

function M.of(win)
  local buf = api.nvim_win_get_buf(win)
  local label = without_text[vim.bo[buf].filetype]
  if label then
    return { name = label, has_no_text = true }
  end
  local special, revision = special_name(win, buf), buffer_names.revision(buf)
  if special then
    return { name = words.clean(special) }
  elseif revision then
    local directory, name = path.split(revision.path)
    return { directory = directory, name = name, note = "@ " .. revision.version }
  elseif vim.b[buf].markdown_source then
    return file_name(vim.b[buf].markdown_source, "preview")
  end
  return file_name(buf)
end

return M
