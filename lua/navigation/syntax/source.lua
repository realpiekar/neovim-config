local big_files = require("big_files")
local disk = require("symbols.store.disk")
local languages = require("symbols.languages")

local api = vim.api
local M = {}

M.query_names = { "references", "definitions", "types", "imports" }

local queries, parsed_files = {}, {}
local joined_gap, most_parsed_files = 12, 12

local function query_for(language, name)
  local key = language .. "/" .. name
  if queries[key] == nil then
    local ok, query = pcall(vim.treesitter.query.get, language, name)
    queries[key] = ok and query or false
  end
  return queries[key]
end

function M.compile_queries(language)
  for _, name in ipairs(M.query_names) do
    query_for(language, name)
  end
end

function M.of_buffer(buf, path)
  local parser = vim.treesitter.get_parser(buf, nil, { error = false })
  local tree = parser and parser:parse()[1]
  if tree then
    local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
    return { text = buf, lines = lines, root = tree:root(), language = parser:lang(), path = path }
  end
end

function M.of_text(text, language, path)
  if not pcall(vim.treesitter.language.add, language) then
    return nil
  end
  local ok, parser = pcall(vim.treesitter.get_string_parser, text, language, { injections = { [language] = "" } })
  local tree = ok and parser:parse()[1]
  if tree then
    local lines = vim.split(text, "\n", { plain = true })
    return { text = text, lines = lines, root = tree:root(), language = language, path = path }
  end
end

local function loaded_buffer(name)
  return vim.iter(api.nvim_list_bufs()):find(function(buf)
    return api.nvim_buf_is_loaded(buf) and api.nvim_buf_get_name(buf) == name
  end)
end

local function parse_file(name, path)
  local language = languages.of_file(name)
  local text = language and disk.read(name)
  return text and M.of_text(text, language, path) or nil
end

local function stamp_of(name)
  local stat = vim.uv.fs_stat(name)
  return stat and stat.size <= big_files.max_bytes and table.concat({ stat.mtime.sec, stat.mtime.nsec, stat.size }, ".")
end

local function remember(name, path, stamp, source)
  table.insert(parsed_files, 1, { name = name, path = path, stamp = stamp, source = source })
  parsed_files[most_parsed_files + 1] = nil
end

local function recently_parsed(name, path, stamp)
  for index, file in ipairs(parsed_files) do
    if file.name == name and file.path == path then
      table.remove(parsed_files, index)
      return file.stamp == stamp and file.source or nil
    end
  end
end

function M.of_file(root, path)
  local name = root .. "/" .. path
  local buf = loaded_buffer(name)
  local source = buf and not big_files.is_big(buf) and M.of_buffer(buf, path) or nil
  local stamp = not source and stamp_of(name)
  if not stamp then
    return source
  end
  source = recently_parsed(name, path, stamp) or parse_file(name, path)
  if source then
    remember(name, path, stamp, source)
  end
  return source
end

function M.text_of(source, node)
  return vim.treesitter.get_node_text(node, source.text)
end

local function has_word(line, text, pattern)
  return line:find(text, 1, true) and line:find(pattern)
end

local function find_rows(source, text)
  local ranges, pattern = {}, "%f[%w_]" .. vim.pesc(text) .. "%f[^%w_]"
  for index, line in ipairs(source.lines) do
    if has_word(line, text, pattern) then
      local last = ranges[#ranges]
      if last and index - last[2] <= joined_gap then
        last[2] = index
      else
        table.insert(ranges, { index - 1, index })
      end
    end
  end
  return ranges
end

function M.rows_with(source, text)
  source.rows_of_words = source.rows_of_words or {}
  source.rows_of_words[text] = source.rows_of_words[text] or find_rows(source, text)
  return source.rows_of_words[text]
end

function M.row_of(node)
  local row = node:start()
  return { { row, row + 1 } }
end

local function named_captures(query, match)
  local captured = {}
  for id, nodes in pairs(match) do
    captured[query.captures[id]] = nodes[1]
  end
  return captured
end

function M.matches(source, name, row_ranges, options)
  local query, found = source and query_for(source.language, name), {}
  for _, range in ipairs(query and (row_ranges or { { 0, -1 } }) or {}) do
    for _, match in query:iter_matches(source.root, source.text, range[1], range[2], options) do
      table.insert(found, named_captures(query, match))
    end
  end
  return found
end

return M
