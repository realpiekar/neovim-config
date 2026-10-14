local file_text = require("ui.search.file_text")
local rows = require("ui.search.everywhere.rows")
local search_hints = require("ui.search.hints")
local M = {}

local refresh_key = "\27r"
local retry_ms = 20

M.refresh_bind = "alt-r"

local function hints(session)
  local shown = {}
  for _, source in ipairs(session.sources) do
    if source.prefix ~= "" then
      table.insert(shown, { key = source.prefix, label = source.label, on = session.source == source })
    end
  end
  vim.list_extend(shown, session.source.hints and session.source.hints() or {})
  table.insert(shown, { key = "F1", label = "Keys" })
  return shown
end

local function choose_source(session, query)
  for _, source in ipairs(session.sources) do
    if source.prefix ~= "" and vim.startswith(query, source.prefix) then
      return source, query:sub(#source.prefix + 1)
    end
  end
  return session.sources[1], query
end

local function find_rows(session, query)
  local source, text = choose_source(session, query)
  if source.show then
    vim.schedule(function()
      source.show(text)
    end)
    return
  end
  session.query, session.source = query, source
  return source.rows(text, session.palette)
end

function M.answer(session, query)
  local found = find_rows(session, query)
  if not found then
    return file_text.read(session.file)
  end
  table.insert(found, 1, "\t" .. search_hints.line(hints(session), session.palette))
  local content = table.concat(found, "\n")
  file_text.write(session.file, content)
  return content
end

function M.selected_rows(session, query, selected)
  local found = find_rows(session, query) or {}
  local entries = {}
  for _, row in ipairs(found) do
    entries[rows.entry(row)] = true
  end
  local is_up_to_date = #selected > 0 and vim.iter(selected):all(function(row)
    return entries[rows.entry(row)] == true
  end)
  return is_up_to_date and selected or { found[1] }
end

local function refresh(session)
  if not vim.api.nvim_buf_is_valid(session.buf or -1) then
    return
  end
  local terminal = vim.bo[session.buf].channel
  if terminal > 0 then
    vim.api.nvim_chan_send(terminal, refresh_key)
  else
    vim.defer_fn(function()
      refresh(session)
    end, retry_ms)
  end
end

function M.open_sources(session)
  session.is_open = true
  for _, source in ipairs(session.sources) do
    if source.open then
      source.open(function()
        refresh(session)
      end)
    end
  end
end

function M.close_sources(session)
  session.is_open = false
  for _, source in ipairs(session.sources) do
    if source.close then
      source.close()
    end
  end
end

function M.new(options)
  local session = { sources = options.sources, file = vim.fn.tempname(), palette = rows.palette() }
  M.open_sources(session)
  M.answer(session, options.query or "")
  return session
end

function M.reopen(session)
  if not session.is_open then
    M.open_sources(session)
    refresh(session)
  end
end

return M
