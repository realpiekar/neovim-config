local api, fn = vim.api, vim.fn
local chunks = require("git.chunks")
local log = require("git.log")
local navigation = require("git.window.navigation")
local selection = require("editing.selection")
local time_slices = require("time_slices")
local M = {}

local refit_ms = 80
local selection_pause = 200

local function all_texts(picture)
  local texts = {}
  for index = 1, #picture.entries + #picture.footer do
    texts[index] = chunks.text(log.chunks(picture, index))
    time_slices.pause()
  end
  return texts
end

local function start_work(window, work, done)
  if window.work then
    window.work.stop()
  end
  window.work = time_slices.run(work, done)
end

function M.compose_visible(window)
  local first, last = unpack(api.nvim_win_call(window.log.win, function()
    return { fn.line("w0"), math.min(fn.line("w0") + fn.winheight(0), fn.line("$")) }
  end))
  local texts = {}
  for index = first, last do
    texts[#texts + 1] = chunks.text(log.chunks(window.picture, index))
  end
  window.log:replace(first, texts)
  window.log:redraw()
end

function M.refit(window)
  local picture = window.picture
  if not picture or not window.log:visible() or picture.columns.width == window.log:width() then
    return
  end
  log.set_width(picture, window.log:width())
  window.stale = true
  M.compose_visible(window)
  window:later("refit", refit_ms, function()
    if window.drawing then
      return
    end
    start_work(window, function()
      return all_texts(picture)
    end, function(texts)
      if window.picture == picture and picture.columns.width == window.log:width() then
        window.stale = false
        window.log:set_texts(texts)
      end
    end)
  end)
end

local function tip_of(window, place)
  for _, worktree in ipairs(window.worktrees) do
    if worktree.path == place.path then
      return worktree.hash
    end
  end
end

local function row_to_keep(window, picture, row, last)
  local before = (window.opened or row > 1) and window.picture
  local entry = before and before.entries[row]
  local wanted = window.jump or entry and entry.hash
  if entry and entry.uncommitted and not picture.row_of[wanted] then
    wanted = tip_of(window, entry.worktree)
  end
  local same_filter = before and before.filter == picture.filter
  return wanted and picture.row_of[wanted] or same_filter and math.min(row, last) or 1
end

local function present(window, picture, texts, refs)
  local row, top = window.log:view()
  local keeps_selection = window.picture and window.picture.filter == picture.filter
    or navigation.is_outside_log_selected(window)
  local target = row_to_keep(window, picture, row, #texts)
  window.picture = picture
  window.drawing = nil
  window.stale = false
  window.log:set_texts(texts)
  if window.jump and picture.row_of[window.jump] then
    window.jump = nil
    window.opened = true
    window.log:go_to(target)
    keeps_selection = false
  else
    window.log:keep_view(target, row, top)
  end
  M.refit(window)
  if keeps_selection then
    navigation.follow_refreshed(window, refs)
  else
    navigation.follow_log(window)
  end
end

local function present_when_free(window, drawing, result, done)
  if not window:alive() or window.drawing ~= drawing then
    return
  elseif selection.is_active() and api.nvim_get_current_win() == window.log.win then
    return window:later("present", selection_pause, function()
      present_when_free(window, drawing, result, done)
    end)
  end
  present(window, result.picture, result.texts, result.refs)
  done()
end

function M.draw(window, data, done)
  local width, drawing = window.log:width(), {}
  window.drawing = drawing
  start_work(window, function()
    local picture = log.build(data, width, window.picture and window.picture.columns)
    return { picture = picture, texts = all_texts(picture), refs = data.refs }
  end, function(result)
    present_when_free(window, drawing, result, done)
  end)
end

function M.cancel(window)
  window.drawing = nil
end

return M
