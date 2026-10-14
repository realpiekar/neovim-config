local big_files = require("big_files")
local languages = require("symbols.languages")
local project = require("project")
local revision_buffer = require("diff.revision_buffer")
local sources = require("navigation.syntax.source")

local api = vim.api
local M = {}

local word_pattern = "[%w_\128-\255]+"

function M.file_of(buf)
  local name = api.nvim_buf_get_name(buf)
  local revision = revision_buffer.parse(name)
  if revision then
    return vim.fs.joinpath(vim.b[buf].repo_root, revision.path), true
  elseif name ~= "" and vim.bo[buf].buftype == "" then
    return vim.uv.fs_realpath(name) or vim.fs.abspath(name), false
  end
end

local function root_of(path)
  local root = project.root()
  if vim.startswith(path, root .. "/") then
    return root
  end
  return vim.fs.root(path, ".git") or vim.fs.dirname(path)
end

local function word_at(line, column)
  local first, last = nil, 0
  repeat
    first, last = line:find(word_pattern, last + 1)
  until not first or last > column
  return first and line:sub(first, last), first and first - 1
end

local function is_name(source, node, word)
  local type = node:type()
  if node:named_child_count() > 0 or type:find("comment") or type:find("string") then
    return false
  end
  local text = sources.text_of(source, node):gsub("^[^%w_\128-\255]+", ""):gsub("[^%w_\128-\255]+$", "")
  return text == word
end

function M.at_cursor()
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local file, is_revision = M.file_of(buf)
  local row, column = unpack(api.nvim_win_get_cursor(win))
  local word, start = word_at(api.nvim_get_current_line(), column)
  if not file or not word then
    return nil
  end
  local root = root_of(file)
  local path = file:sub(#root + 2)
  local origin = {
    win = win, buf = buf, root = root, path = path, is_revision = is_revision, word = word, row = row - 1, column = start,
    language = languages.of_path(path),
  }
  local source = not big_files.is_big(buf) and sources.of_buffer(buf, path) or nil
  local node = source and source.root:named_descendant_for_range(row - 1, start, row - 1, start + #word)
  origin.source = source
  origin.node = node and is_name(source, node, word) and node or nil
  return origin
end

return M
