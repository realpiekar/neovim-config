local document = require("replace.document")
local edits_of = require("replace.edits")
local encoding = require("replace.document.encoding")
local process = require("replace.search.process")
local query = require("ui.search.text.query")
local structure = require("replace.search.structure")
local text = require("replace.search.text")
local time_slices = require("time_slices")

local M = {}

local Search = {}
Search.__index = Search

local function by_path(one, other)
  return one.path < other.path
end

local function matches_text(edits, content)
  return vim.iter(edits):all(function(edit)
    return content:sub(edit.start + 1, edit.finish) == edit.found
  end)
end

local function without_empty_changes(edits)
  return vim.tbl_filter(function(edit)
    return edit.replacement ~= edit.found
  end, edits)
end

local function fits_encoding(edits, content)
  return vim.iter(edits):all(function(edit)
    return not edit.replacement:find("[\128-\255]")
  end) or encoding.is_utf8(content)
end

function Search:leave_out(path, reason)
  table.insert(self.left_out, { path = path, reason = reason })
end

function Search:add(path, place, read, edits)
  edits = without_empty_changes(edits_of.without_overlaps(edits))
  if not matches_text(edits, read.text) then
    self:leave_out(path, "changed during the search")
  elseif not read.buf and not fits_encoding(edits, read.text) then
    self:leave_out(path, "not UTF-8")
  elseif #edits > 0 then
    table.insert(self.files, { path = path, place = place, text = read.text, edits = edits })
    self.changes = self.changes + #edits
  end
end

function Search:absolute(path)
  return vim.startswith(path, "/") and path or vim.fs.joinpath(self.request.options.cwd, path)
end

function Search:place_of(path)
  local buf, file = self.request.buffer_of(path), self:absolute(path)
  return { buf = buf, file = not buf and (vim.uv.fs_realpath(file) or file) or nil }
end

local function shown_path(place, path)
  if place.buf then
    local name = vim.api.nvim_buf_get_name(place.buf)
    return name == "" and ("Untitled (buffer %d)"):format(place.buf) or vim.fn.fnamemodify(name, ":~:.")
  end
  return vim.startswith(path, "/") and vim.fn.fnamemodify(path, ":~") or path
end

function Search:read_files(found)
  local buffers, unlike_disk = document.open_buffers(), {}
  local paths = vim.tbl_filter(query.accepts(self.request.options), vim.tbl_keys(found))
  table.sort(paths)
  for _, path in ipairs(paths) do
    time_slices.pause()
    local place = self:place_of(path)
    local shown = shown_path(place, path)
    local read, problem = document.read(place, buffers)
    if not read then
      self:leave_out(shown, problem)
    elseif read.is_plain then
      self:add(shown, place, read, found[path])
    else
      table.insert(unlike_disk, { path = shown, place = place, read = read })
    end
  end
  return unlike_disk
end

local function write_copies(items, folder)
  local by_copy = {}
  for index, item in ipairs(items) do
    local copy = ("%s/%d/%s"):format(folder, index, vim.fs.basename(item.path))
    vim.fn.mkdir(vim.fs.dirname(copy), "p")
    local file = assert(io.open(copy, "wb"))
    file:write(item.read.text)
    file:close()
    by_copy[copy] = item
    time_slices.pause()
  end
  return by_copy
end

function Search:read_copies(items)
  local folder = vim.fn.tempname()
  local by_copy = write_copies(items, folder)
  local options = vim.tbl_extend("force", self.request.options, {
    scope = { files = vim.tbl_keys(by_copy) }, filter = "",
  })
  local found, problem = self.tool.search(options, self.request.replacement)
  vim.fn.delete(folder, "rf")
  for copy, edits in pairs(found or {}) do
    local item = by_copy[self:absolute(copy)]
    self:add(item.path, item.place, item.read, edits)
  end
  return problem
end

function Search:run()
  local found, problem = self.tool.search(self.request.options, self.request.replacement)
  if not found then
    return { problem = problem }
  end
  local unlike_disk = self:read_files(found)
  problem = unlike_disk[1] and self:read_copies(unlike_disk) or nil
  if self.changes > process.most_changes then
    return { problem = process.too_many }
  end
  table.sort(self.files, by_path)
  table.sort(self.left_out, by_path)
  return { files = self.files, left_out = self.left_out, problem = problem }
end

function M.run(request)
  return setmetatable({
    request = request, tool = request.is_structural and structure or text, files = {}, left_out = {}, changes = 0,
  }, Search):run()
end

return M
