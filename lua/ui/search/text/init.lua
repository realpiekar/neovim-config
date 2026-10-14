local background_nvim = require("background_nvim")
local file_text = require("ui.search.file_text")
local header = require("ui.search.text.header")
local keys = require("ui.search.text.keys")
local preselected = require("ui.search.text.preselected")
local query = require("ui.search.text.query")
local selection = require("editing.selection")
local sessions = require("ui.search.text.session")
local state = require("ui.search.text.state")

local M = {}

local gutter_columns = 4
local first_result_row = 5

local function search_command(session)
  local worker = vim.api.nvim_get_runtime_file("scripts/search_text.lua", false)[1]
  local command = background_nvim.command({ "-u", "NONE", "-i", "NONE", "-l", worker, session.request })
  return table.concat(vim.tbl_map(vim.fn.shellescape, command), " ")
end

local function remember_query(session)
  local config = require("fzf-lua.config")
  local live_query = file_text.read(session.live_query) or ""
  state.add_query(live_query)
  if session.filtering and config.__resume_data then
    config.resume_set("query", live_query, config.__resume_data.opts)
  end
end

local function code_of_this_file(session)
  local filetype = vim.bo[session.buf].filetype
  return function(row_text, row)
    if session.scope == "file" and row >= first_result_row then
      local number, code = row_text:match("(%d+)  (.*)$")
      return "", number, code, filetype
    end
  end
end

local function without_shown_part(entry)
  return (entry:gsub("^(.-:%d+:%d+:)\t.*$", "%1"))
end

local function window_options(session, selected_query)
  return {
    title = " " .. (session.purpose and session.purpose.title or "Find in Files") .. " ",
    treesitter = { enabled = true, fzf_colors = false },
    on_create = function(event)
      if event.bufnr ~= session.fzf_buf then
        session.fzf_buf, session.filtering = event.bufnr, false
        keys.map(session, event.bufnr)
      end
      session.colors = header.colors()
      session.columns = vim.api.nvim_win_get_width(event.winid) - gutter_columns
      sessions.write(session)
      if selected_query then
        preselected.select(event.winid, event.bufnr, selected_query)
        selected_query = nil
      end
    end,
    on_close = function()
      preselected.release()
      remember_query(session)
    end,
  }
end

local function open(opts)
  local session = sessions.new(opts)
  local queries = state.queries()
  vim.fn.writefile(queries, session.history)
  local last_query = opts.starts_with_last_query and queries[#queries] or nil
  local command = search_command(session)
  local fzf_keys = keys.fzf(session, command)
  require("fzf-lua").fzf_live(command .. " <query>", {
    cwd = session.cwd, query = opts.query or last_query, exec_empty_query = true, previewer = "builtin",
    find_matches = function(shown_query)
      return sessions.preview_arguments(session, shown_query)
    end,
    keymap = { fzf = fzf_keys }, actions = keys.actions(session, fzf_keys), winopts = window_options(session, last_query),
    fzf_opts = {
      ["--history"] = session.history, ["--multi"] = not session.purpose, ["--delimiter"] = "\t", ["--with-nth"] = "2..",
      ["--tabstop"] = 1, ["--tiebreak"] = "index", ["--read0"] = true, ["--print0"] = true,
    },
    _fmt = { from = without_shown_part },
    _treesitter = code_of_this_file(session),
  })
end

function M.live_grep(opts)
  open({ cwd = opts and opts.cwd, starts_with_last_query = true })
end

local function take_selected_query()
  local selected = table.concat(selection.text(), query.line_break)
  vim.cmd("normal! \27")
  return query.protect(selected)
end

function M.grep_selection()
  open({ query = take_selected_query(), switches = { word = false, regex = false } })
end

function M.grep_word()
  open({ query = vim.fn.expand("<cword>"), switches = { word = true, regex = false } })
end

function M.open_for(purpose)
  local word = vim.fn.expand("<cword>")
  if selection.is_active() then
    open({ purpose = purpose, query = take_selected_query(), switches = { case = true, word = false, regex = false } })
  elseif word ~= "" then
    open({ purpose = purpose, query = query.protect(word), switches = { case = true, word = true, regex = false } })
  else
    open({ purpose = purpose, starts_with_last_query = true })
  end
end

function M.this_file()
  open({ scope = "file" })
end

function M.open_files()
  open({ scope = "open" })
end

return M
