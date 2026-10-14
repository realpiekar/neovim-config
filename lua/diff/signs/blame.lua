local api = vim.api
local git = require("git.changes")
local file_text = require("diff.signs.file_text")
local popup = require("diff.signs.popup")
local tracked_buffer = require("diff.signs.tracked_buffer")
local M = {}

local function describe(commit)
  if not commit.committed then
    return { { { "Not Committed Yet", "Label" } } }
  end
  return {
    {
      { commit.abbrev, "Directory" }, { " ", "NormalFloat" }, { commit.author .. " ", "MoreMsg" },
      { os.date("(%Y-%m-%d %H:%M)", commit.time), "Label" }, { ":", "NormalFloat" },
    },
    { { commit.summary, "NormalFloat" } },
  }
end

local function blame_line(state, lnum)
  local text, format = file_text.read_buffer(state.buf, state.index), file_text.format_of(state.buf)
  local above = vim.tbl_extend("force", text, { lines = vim.list_slice(text.lines, 1, lnum - 1), eol = true })
  local bytes, offset = file_text.to_bytes(text, format), #file_text.to_bytes(above, format)
  return git.blame(state.repo, state.path, bytes, offset, text.ending == "\r")
end

function M.show()
  if popup.focus() then
    return
  end
  local state = tracked_buffer.current()
  if not state then
    return
  end
  local win, lnum = api.nvim_get_current_win(), api.nvim_win_get_cursor(0)[1]
  local function here()
    return api.nvim_get_current_win() == win and api.nvim_get_current_buf() == state.buf
      and api.nvim_win_get_cursor(win)[1] == lnum
  end
  local loading = vim.defer_fn(function()
    if here() then
      popup.open({ { { "Loading...", "Title" } } })
    end
  end, 1000)
  git.start(function()
    local ok, commit = pcall(blame_line, state, lnum)
    loading:stop()
    if not ok then
      popup.close()
      error(commit, 0)
    elseif here() then
      popup.open(describe(commit))
    end
  end)
end

return M
