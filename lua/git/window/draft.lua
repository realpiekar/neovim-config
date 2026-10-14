local M = {}

local drafts = {}

function M.of(path)
  drafts[path] = drafts[path] or { checks = {}, lines = { "" } }
  return drafts[path]
end

function M.is_blank(lines)
  return not table.concat(lines, "\n"):find("%S")
end

function M.start_amend(draft, hash, message)
  draft.amend = hash
  draft.saved = draft.lines
  draft.loaded = message
end

function M.stop_amend(draft)
  draft.amend, draft.saved, draft.loaded = nil, nil, nil
end

function M.is_untouched_amend(draft)
  return table.concat(draft.lines, "\n") == draft.loaded
end

local function key_of(file)
  return (file.untracked and "?" or "/") .. file.path
end

local function is_chosen(draft, file)
  if file.own_history then
    return false
  end
  local choice = draft.checks[key_of(file)]
  if choice == nil then
    return not file.untracked
  end
  return choice
end

function M.committing(window)
  local place = window.shown and window.shown.kind == "changes" and window.shown.item
  if place and not place.operation and (place.changes and place.changes.conflicts or 0) == 0 then
    return place
  end
end

function M.current(window)
  local place = M.committing(window)
  return place and M.of(place.path), place
end

function M.choosing(window)
  local place = M.committing(window)
  return place ~= nil and window.details ~= nil and window.details.path == place.path
end

function M.changed_files(window)
  return M.choosing(window) and window.details.files or {}
end

function M.chosen_files(window)
  local draft = M.current(window)
  return vim.tbl_filter(function(file)
    return is_chosen(draft, file)
  end, M.changed_files(window))
end

function M.check_state(window, files)
  local draft, on, off = M.current(window), 0, 0
  for _, file in ipairs(files) do
    if is_chosen(draft, file) then
      on = on + 1
    elseif not file.own_history then
      off = off + 1
    end
  end
  if on > 0 and off > 0 then
    return "mixed"
  end
  return on > 0 and "on" or off > 0 and "off" or nil
end

function M.toggle(window, files)
  local draft = M.current(window)
  local chosen = M.check_state(window, files) ~= "on"
  for _, file in ipairs(files) do
    draft.checks[key_of(file)] = chosen
  end
end

return M
