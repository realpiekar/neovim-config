local changes = require("ui.explorer.changes")
local naming = require("ui.explorer.naming")
local popup = require("popup")
local M = {}

local most_listed_paths = 10

local function describe(paths)
  if #paths == 1 then
    local is_folder = vim.fn.isdirectory(paths[1]) == 1
    return vim.fs.basename(paths[1]), { changes.shown_path(paths[1]) .. (is_folder and " and everything in it" or "") }
  end
  local lines = vim.tbl_map(changes.shown_path, vim.list_slice(paths, 1, most_listed_paths))
  if #paths > most_listed_paths then
    table.insert(lines, ("and %d more"):format(#paths - most_listed_paths))
  end
  return #paths .. " files", lines
end

local function chosen_paths(picker, or_current)
  return vim.tbl_map(Snacks.picker.util.path, picker:selected({ fallback = or_current }))
end

function M.explorer_move(picker)
  local paths, folder = chosen_paths(picker, false), picker:dir()
  if #paths == 0 then
    return naming.explorer_rename(picker, picker:current())
  end
  local what, lines = describe(paths)
  popup.dialog({
    title = ("Move %s to %s?"):format(what, changes.shown_path(folder)), text = lines, default = 2,
    buttons = { { label = "Cancel" }, {
      label = "Move",
      action = function()
        local changed = { folder }
        for _, from in ipairs(paths) do
          Snacks.rename.rename_file({ from = from, to = folder .. "/" .. vim.fs.basename(from) })
          table.insert(changed, vim.fs.dirname(from))
        end
        picker.list:set_selected()
        changes.show(picker, changed, folder)
      end,
    } },
  })
end

local function can_use_trash(path)
  return Snacks.explorer.config.trash and vim.iter(require("snacks.explorer.actions").get_trash_cmds(path)):any(function(command)
    return vim.fn.executable(command[1]) == 1
  end)
end

local function delete(picker, paths)
  local changed = {}
  for _, path in ipairs(paths) do
    local deleted, problem = require("snacks.explorer.actions").trash(path)
    if deleted then
      Snacks.bufdelete({ file = path, force = true })
    else
      vim.notify(("Failed to delete %s: %s"):format(changes.shown_path(path), problem), vim.log.levels.ERROR)
    end
    table.insert(changed, vim.fs.dirname(path))
  end
  picker.list:set_selected()
  changes.show(picker, changed)
end

function M.explorer_del(picker)
  local paths = chosen_paths(picker, true)
  if #paths == 0 then
    return
  end
  local what, lines = describe(paths)
  popup.dialog({
    title = ("Delete %s?"):format(what), text = lines,
    buttons = { { label = "Cancel" }, {
      label = can_use_trash(paths[1]) and "Move to Trash" or "Permanently Delete", danger = true,
      action = function()
        delete(picker, paths)
      end,
    } },
  })
end

return M
