local api = vim.api
local big_files = require("big_files")
local local_name = require("replace.rename.local_name")
local new_text = require("replace.rename.new_text")
local popup = require("popup")
local report = require("replace.report")
local selection = require("editing.selection")
local words = require("text")

local M = {}

local named_arguments = {
  parameters = true, default_parameter = true, typed_parameter = true, typed_default_parameter = true, parameter = true,
}

local function is_valid(name, edits, new)
  if not new:find("^[%a_$\128-\255][%w_$\128-\255]*$") then
    return false
  elseif name.root:has_error() then
    return true
  end
  local text = table.concat(new_text.lines(name.buf, edits), "\n") .. "\n"
  return not vim.treesitter.get_string_parser(text, name.language):parse()[1]:root():has_error()
end

local function doubt_about(name, new)
  if name:is_used_as_variable(new) then
    return "is already used in this scope"
  elseif vim.treesitter.language.inspect(name.language).symbols[('"%s"'):format(new)] ~= nil then
    return "is a word of the language"
  end
end

local function can_be_passed_by_name(name)
  return (name.language == "python" or name.language == "scala") and vim.iter(name.symbol.definitions):any(function(place)
    return named_arguments[name:node_at(place):parent():type()] ~= nil
  end)
end

local function rename(name, edits, new)
  local passed_by_name = can_be_passed_by_name(name)
  new_text.write(name.buf, edits)
  local message = ("Renamed %s to %s in %s"):format(name.symbol.text, new, words.plural(#edits, "place"))
  if passed_by_name then
    report.warn(("%s. Not changed: calls with %s="):format(message, name.symbol.text))
  else
    report.say(message)
  end
end

local function rename_to(name, new)
  local edits = new_text.edits(name, new)
  if new == name.symbol.text then
    return
  elseif not is_valid(name, edits, new) then
    report.warn(("%s cannot be a name here"):format(new == "" and "Empty text" or new))
    return
  end
  local doubt = doubt_about(name, new)
  if doubt then
    popup.dialog({
      title = ("%s %s"):format(new, doubt), text = "Rename anyway?",
      buttons = { { label = "Cancel" }, { label = "Rename", action = function() rename(name, edits, new) end } },
    })
  else
    rename(name, edits, new)
  end
end

local function offer_replace(shown, reason, replace_in_files)
  popup.dialog({
    title = ("%s %s"):format(shown, reason), text = "Replace it in the whole project?", default = 2,
    buttons = { { label = "Cancel" }, { label = "Replace in Files", action = replace_in_files } },
  })
end

local function is_on_name(column)
  local name_character = ("\\%%%dc\\k"):format(column + 1)
  return vim.fn.match(api.nvim_get_current_line(), name_character) >= 0
end

function M.start(replace_in_files)
  local buf, lnum, column = api.nvim_get_current_buf(), unpack(api.nvim_win_get_cursor(0))
  if selection.reject_locked_buffer() then
    return
  elseif not is_on_name(column) then
    report.warn("No name under the cursor")
    return
  elseif big_files.is_big(buf) then
    report.warn("This file is too big to know its scopes")
    return
  end
  local name, reason = local_name.find(buf, lnum - 1, column)
  if not name then
    offer_replace(vim.fn.expand("<cword>"), reason, replace_in_files)
    return
  end
  local old = name.symbol.text
  popup.prompt({
    title = "Rename " .. old, default = old, selected_text = { first = 0, last = #old }, verb = "Rename",
    submit = function(new)
      local found = api.nvim_buf_is_loaded(buf) and local_name.find(buf, lnum - 1, column)
      if found and found.symbol.text == old then
        rename_to(found, new)
      else
        report.warn("The text changed in the meantime, nothing was renamed")
      end
    end,
  })
end

return M
