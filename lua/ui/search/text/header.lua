local text = require("text")
local search_hints = require("ui.search.hints")

local M = {}

local widest_folder = 24
local scope_names = { project = "Project", open = "Open files", changed = "Changed files", file = "This file" }

M.switches = {
  { name = "case", key = "ctrl-l", label = "Match case" },
  { name = "word", key = "ctrl-o", label = "Words" },
  { name = "regex", key = "ctrl-r", label = "Regex" },
}

function M.colors()
  return search_hints.colors({ name = "Title", match = "Search" })
end

local function hint(key, label, is_on)
  local letter = key:match("^ctrl%-(.)$")
  return { key = letter and "^" .. letter:upper() or key:gsub("^%l", string.upper), label = label, on = is_on }
end

local function scope_label(session)
  local searches_other_project = session.cwd ~= vim.uv.fs_realpath(vim.fn.getcwd())
  if session.scope == "folder" or session.scope == "project" and searches_other_project then
    local folder = session.scope == "folder" and session.folder or session.cwd
    return "Folder " .. text.shorten(vim.fn.fnamemodify(folder, ":~:."), widest_folder)
  end
  return scope_names[session.scope]
end

local function result_keys(session)
  return {
    { key = "ctrl-g", label = "Filter results", is_on = session.filtering },
    { key = "ctrl-q", label = "Keep as list" },
  }
end

function M.text(session)
  local hints = vim.tbl_map(function(switch)
    return hint(switch.key, switch.label, session.switches[switch.name])
  end, M.switches)
  table.insert(hints, hint("ctrl-x", scope_label(session), session.scope ~= "project"))
  for _, key in ipairs(session.purpose and session.purpose.keys or result_keys(session)) do
    table.insert(hints, hint(key.key, key.label, key.is_on))
  end
  return search_hints.line(hints, session.colors)
end

return M
