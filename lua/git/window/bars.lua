local actions = require("git.actions")
local chunks = require("git.chunks")
local draft = require("git.window.draft")
local file_list = require("git.file_list")
local filters = require("git.filters")
local tree = require("git.tree")
local words = require("text")
local M = {}

local toolbar = { "refresh", "fetch", "pull", "push", "commit_files" }
local banner_actions = { "continue_operation", "abort_operation", "open_conflicts", "mark_resolved" }
local operations = {
  rebase = "Rebase", merge = "Merge", ["cherry-pick"] = "Cherry-pick", revert = "Revert", am = "Applying patches",
  bisect = "Bisect",
}
M.empty = { { " ", "GitWindowStatus" } }

function M.spread(width, left, right)
  local row = vim.list_extend({}, left)
  row[#row + 1] = { (" "):rep(math.max(0, width - chunks.width(left) - chunks.width(right))), "GitWindowBar" }
  return vim.list_extend(row, right)
end

function M.first_fitting(width, variants)
  for index, variant in ipairs(variants) do
    if index == #variants or chunks.width(variant.left) + chunks.width(variant.right) <= width then
      return M.spread(width, variant.left, variant.right)
    end
  end
end

local function button(window, id)
  local action = actions.actions[id]
  if window.running[id] then
    return { " " .. action.icon .. " " .. action.busy .. "… ", "GitWindowToolDisabled" }
  end
  local text = " " .. (action.icon or "") .. " " .. (action.tool or action.label) .. " "
  if window.data and actions.enabled(id, window) then
    return { text, "GitWindowTool", { action = id }, "GitWindowToolHover" }
  end
  return { text, "GitWindowToolDisabled" }
end

local function close_button(id)
  return { " × ", "GitWindowTool", { action = id }, "GitWindowToolHover" }
end

function M.log(window)
  local tools = {}
  for index, id in ipairs(toolbar) do
    tools[index] = button(window, id)
  end
  local menu = { { " Git ▾ ", "GitWindowTool", { action = "repository_menu" }, "GitWindowToolHover" } }
  local function variant(chips, right)
    local left = { { " ", "GitWindowBar" } }
    if not window.tree:visible() then
      left[#left + 1] = button(window, "tree_pane")
    end
    if not window.files:visible() then
      right = vim.list_extend({}, right)
      right[#right + 1] = button(window, "details_pane")
    end
    return { left = vim.list_extend(left, chips), right = right }
  end
  return M.first_fitting(window.log:width(), {
    variant(filters.chips(window.filter), tools),
    variant(filters.chips(window.filter), menu),
    variant(filters.short_chips(window.filter), menu),
  })
end

local function status_text(window)
  local message, picture = window.message, window.picture
  if window.busy then
    return { { "  " .. window.busy .. "…", "GitWindowStatus" } }
  elseif message then
    local row = { { "  " .. words.shorten(message.text, math.max(20, window.log:width() - 30)) .. "  ", "GitWindowStatus" } }
    if message.button then
      row[2] = { message.button.label, "GitWindowLink", { call = message.button.action }, "GitWindowLinkHover" }
    end
    return row
  elseif not picture or window.loading and window.loading.early then
    return { { "  Loading…", "GitWindowStatusMuted" } }
  end
  local count = picture.more and "First " .. picture.count .. " commits" or words.plural(picture.count, "commit")
  return { { "  " .. count, "GitWindowStatusMuted" } }
end

function M.status(window)
  return M.spread(window.log:width(), status_text(window), {
    { " g? Keys ", "GitWindowStatusMuted", { action = "help" }, "GitWindowLinkHover" },
  })
end

function M.tree(window)
  local buttons = { button(window, "new_branch_here"), button(window, "new_worktree_here") }
  return M.spread(window.tree:width(), buttons, { close_button("tree_pane") })
end

local function choice_summary(window)
  local all, chosen = draft.changed_files(window), draft.chosen_files(window)
  if #all == 0 then
    return {}
  end
  local title = ("%d of %s"):format(#chosen, words.plural(#all, "file"))
  local row = { { " ", "GitWindowTool" }, file_list.box(draft.check_state(window, all), { check = all }) }
  return vim.list_extend(row, file_list.summary(chosen, title))
end

function M.files(window)
  local summary = {}
  if draft.committing(window) then
    summary = choice_summary(window)
  elseif window.details and window.details.files then
    summary = file_list.summary(window.details.files)
  end
  return M.spread(window.files:width(), summary, { close_button("details_pane") })
end

function M.message_title(window)
  local width = window.editor:width()
  local current, place = draft.current(window)
  if not place then
    return M.spread(width, {}, {})
  end
  local amend = place.hash and {
    file_list.box(current.amend and "on" or "off", { action = "amend" }),
    { "Amend ", "GitWindowTool", { action = "amend" }, "GitWindowToolHover" },
  } or {}
  local room = width - (place.hash and 9 or 0) - 4
  local name = words.shorten(words.clean(place.name), math.max(8, math.floor(room / 2)))
  local branch = words.shorten(place.branch or "detached", math.max(6, room - words.width(name)))
  return M.spread(width, { { " " .. name, "GitWindowCurrent" }, { "  " .. branch, "GitWindowMuted" } }, amend)
end

function M.message_buttons(window)
  local current, place = draft.current(window)
  if not place then
    return M.empty
  end
  local gap = { " ", "GitWindowStatus" }
  if window.running.commit_files then
    return { gap, { " Committing… ", "PopupButtonDisabled", nil, "PopupButtonFocusHover" }, gap }
  end
  local label = current.amend and " Amend Commit " or " Commit "
  local row = { gap, { label, "PopupButtonFocus", { action = "commit_now" }, "PopupButtonFocusHover" }, gap }
  if place.branch and #window.refs.remote_names > 0 then
    label = current.amend and " Amend and Push… " or " Commit and Push… "
    vim.list_extend(row, { { label, "PopupButton", { action = "commit_and_push" }, "PopupButtonHover" }, gap })
  end
  return row
end

local function banner_texts(place, conflicts)
  local count = conflicts > 0 and words.plural(conflicts, "conflict") or nil
  if not place.operation then
    return count, "Edit the files, save them, then mark them as resolved."
  end
  local branch = place.operation_branch and " of " .. words.shorten(place.operation_branch, 30) or ""
  local text = operations[place.operation] .. branch .. " in progress"
  if place.operation == "bisect" then
    return text, ""
  elseif count then
    return text .. ", " .. count, "Edit the files, save them, then continue."
  end
  return text, "No conflicts left. Continue to finish."
end

function M.banner(width, place, conflicts)
  local text, hint = banner_texts(place, conflicts)
  local row = tree.line(width, {
    { "  \u{f071} ", "GitWindowBannerIcon" }, { text .. "   ", "GitWindowBanner" }, { hint, "GitWindowBannerHint" },
  }, {})
  row.background = "GitWindowBanner"
  return row
end

function M.banner_buttons(window)
  local row = { { "   ", "GitWindowBanner" } }
  for _, id in ipairs(banner_actions) do
    if actions.enabled(id, window) then
      local label = " " .. actions.label(id, window) .. " "
      row[#row + 1] = { label, "GitWindowBannerButton", { action = id }, "GitWindowBannerButtonHover" }
      row[#row + 1] = { " ", "GitWindowBanner" }
    end
  end
  return row
end

return M
