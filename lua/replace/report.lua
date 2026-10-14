local popup = require("popup")
local words = require("text")

local M = {}

local most_named_files = 3
local message_margin = 12

local function count(changes, files)
  return words.plural(changes, "change") .. " in " .. words.plural(files, "file")
end

local function name_files(paths)
  local names = vim.list_slice(paths, 1, most_named_files)
  local others = #paths - #names
  return table.concat(names, ", ") .. (others > 0 and " and " .. others .. " more" or "")
end

function M.say(message, level)
  vim.notify(words.fit(message, vim.o.columns - message_margin), level)
end

function M.progress(message)
  vim.api.nvim_echo({ { message } }, false, {})
end

function M.warn(message)
  M.say(message, vim.log.levels.WARN)
end

function M.summary(totals)
  local rejected = totals.rejected > 0 and (", %d rejected"):format(totals.rejected) or ""
  return count(totals.changes, totals.files) .. rejected
end

function M.left_out(title, items, notes)
  local lines = vim.tbl_map(function(item)
    return ("%s (%s)"):format(item.path, item.reason)
  end, items)
  table.insert(lines, 1, "Left out:")
  popup.dialog({ title = title, text = vim.list_extend(lines, notes or {}) })
end

function M.finished(verb, result, hint)
  local done, notes = verb .. " " .. count(result.changes, result.files), {}
  if #result.unsaved > 0 then
    table.insert(notes, "Not saved yet: " .. name_files(result.unsaved))
  end
  if hint and result.files > 0 then
    table.insert(notes, hint)
  end
  if #result.left_out > 0 then
    M.left_out(done, result.left_out, vim.list_extend({ "" }, notes))
  else
    M.say(table.concat({ done, unpack(notes) }, ". "))
  end
end

return M
