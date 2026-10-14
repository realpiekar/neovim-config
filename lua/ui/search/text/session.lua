local file_text = require("ui.search.file_text")
local header = require("ui.search.text.header")
local query = require("ui.search.text.query")
local requests = require("ui.search.text.request")
local scopes = require("ui.search.text.scope")
local state = require("ui.search.text.state")

local M = {}

local scope_order = { "project", "folder", "open", "changed" }
local most_lines, most_lines_in_file, most_buffer_lines = 10000, 1000, 100000

local function save_icons(path)
  local devicons = require("fzf-lua.devicons")
  devicons.load({ icon_padding = "" })
  local module = vim.api.nvim_get_runtime_file("lua/fzf-lua/devicons.lua", false)[1]
  local fzf_lua = module and vim.fs.dirname(vim.fs.dirname(module))
  file_text.write(path, vim.json.encode({ fzf_lua = fzf_lua, state = devicons.state() }))
end

function M.new(opts)
  local directory = vim.fn.tempname()
  vim.fn.mkdir(directory, "p")
  local buf = vim.api.nvim_get_current_buf()
  local cwd = vim.uv.fs_realpath(opts.cwd or vim.fn.getcwd())
  local session = {
    buf = buf, cwd = cwd, directory = directory, folder = scopes.folder(buf), recent = scopes.recent_files(buf, cwd),
    scope = opts.scope or "project", switches = vim.tbl_extend("force", state.switches(), opts.switches or {}),
    filtering = false, purpose = opts.purpose,
  }
  for _, name in ipairs({ "request", "header", "status", "live_query", "icons", "changed_list", "history" }) do
    session[name] = directory .. "/" .. name
  end
  file_text.write(session.status, "")
  save_icons(session.icons)
  return session
end

local function layout(session)
  if session.scope == "file" then
    return "one_file"
  end
  return session.filtering and "single" or "grouped"
end

local function searched_places(session)
  if session.scope == "file" or session.scope == "open" then
    local bufs = session.scope == "file" and { session.buf } or scopes.open_buffers()
    local files, unsaved = scopes.buffer_files(bufs, session.cwd, session.directory)
    return {
      scope = { files = files }, unsaved = unsaved, recent = {}, lists_all_lines = true, most_lines = most_buffer_lines,
    }
  end
  local scope = vim.empty_dict()
  scope.folder = session.scope == "folder" and session.folder or nil
  scope.changed = session.scope == "changed" or nil
  return {
    scope = scope, unsaved = vim.empty_dict(), recent = session.recent,
    most_lines = most_lines, most_lines_in_file = most_lines_in_file,
  }
end

function M.write(session)
  local request = vim.tbl_extend("error", searched_places(session), {
    cwd = session.cwd, switches = session.switches, filtering = session.filtering, layout = layout(session),
    colors = session.colors, columns = session.columns, icons = session.icons, status = session.status,
    live_query = session.live_query, changed_list = session.changed_list,
  })
  file_text.write(session.request, vim.json.encode(request))
  file_text.write(session.header, header.text(session) .. "\n")
end

function M.accepted(session, typed)
  local request = vim.json.decode(file_text.read(session.request))
  return {
    options = requests.options(request, typed, session.directory),
    buffer_of = function(path)
      return vim.tbl_get(request.unsaved, path, "buf")
    end,
  }
end

function M.flip_switch(session, name)
  session.switches[name] = not session.switches[name]
  state.save_switch(name, session.switches[name])
end

function M.next_scope(session)
  local place = vim.fn.index(scope_order, session.scope) + 1
  repeat
    place = place % #scope_order + 1
  until scope_order[place] ~= "folder" or session.folder
  session.scope = scope_order[place]
  vim.fn.delete(session.changed_list)
end

function M.preview_arguments(session, shown_query)
  local text = session.filtering and file_text.read(session.live_query) or shown_query or ""
  local pattern = query.split(text)
  if pattern ~= "" then
    local options = { query = pattern, scope = { files = { "-" } } }
    return query.arguments(vim.tbl_extend("error", options, session.switches))
  end
end

return M
