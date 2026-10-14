local api = vim.api
local draft = require("git.window.draft")
local status = require("git.window.status")
local view = require("git.window.view")
local words = require("text")
local M = {}

local ns = api.nvim_create_namespace("git_window_message")

function M.is_typing(window)
  return api.nvim_get_current_win() == window.editor.win and api.nvim_get_mode().mode:sub(1, 1) == "i"
end

local function write(window, lines, fresh)
  local buf = window.editor.buf
  if fresh then
    vim.bo[buf].undolevels = -1
  end
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].undolevels = vim.go.undolevels
end

function M.set_lines(window, path, lines, fresh)
  if window.drafted == path and api.nvim_buf_is_valid(window.editor.buf) then
    write(window, lines, fresh)
  else
    draft.of(path).lines = lines
  end
end

function M.load(window, path)
  if window.drafted ~= path then
    window.drafted = path
    write(window, draft.of(path).lines, true)
  end
end

local function show_placeholder(buf)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  if api.nvim_buf_line_count(buf) == 1 and api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "" then
    api.nvim_buf_set_extmark(buf, ns, 0, 0, {
      virt_text = { { "Commit message", "GitWindowMuted" } }, virt_text_pos = "overlay",
    })
  end
end

function M.prepare(window)
  local buf = window.editor.buf
  vim.bo[buf].modifiable = true
  show_placeholder(buf)
  api.nvim_buf_attach(buf, false, {
    on_lines = function()
      if window.drafted then
        draft.of(window.drafted).lines = api.nvim_buf_get_lines(buf, 0, -1, false)
      end
      vim.schedule(function()
        if window:alive() then
          show_placeholder(buf)
        end
      end)
    end,
  })
end

local function leave_amend(window, place)
  local current = draft.of(place.path)
  local saved = current.saved
  if draft.is_untouched_amend(current) or not draft.is_blank(saved) then
    M.set_lines(window, place.path, saved)
  end
  draft.stop_amend(current)
  view.render_bars(window)
end

function M.toggle_amend(window)
  local current, place = draft.current(window)
  if current.amend then
    return leave_amend(window, place)
  end
  window.repo:commit(place.hash, function(commit, problem)
    if not window:alive() or current.amend then
      return
    elseif problem then
      return status.say(window, "Cannot read the last commit: " .. words.clean(problem))
    end
    draft.start_amend(current, place.hash, commit.message)
    M.set_lines(window, place.path, vim.split(commit.message, "\n", { plain = true }))
    view.render_bars(window)
  end)
end

function M.forget_old_amend(window, place)
  local current = draft.of(place.path)
  if current.amend and current.amend ~= place.hash and not window.running.commit_files then
    if draft.is_untouched_amend(current) then
      M.set_lines(window, place.path, current.saved)
    end
    draft.stop_amend(current)
    status.say(window, "There is a newer commit in " .. place.name .. ", so Amend is off")
  end
end

return M
