vim.opt.rtp:prepend(vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(arg[0])))))

local kinds = require("symbols.kinds")
local lock = require("symbols.build.lock")
local rows = require("symbols.rows")
local manifests = require("symbols.store.manifest")
local search = require("symbols.store.search")

local poll_ms, longest_silence_ms, longest_build_ms = 100, 3000, 24 * 60 * 60 * 1000
local directory, only_types, follows = arg[1], arg[2] == "types", arg[3] == "follow"
local sections = only_types and kinds.type_sections or kinds.all_sections
local printed_segments, printed_files = {}, {}

local function write(text)
  if not io.stdout:write(text) then
    os.exit(1)
  end
end

local function print_fresh_rows(text)
  for line in text:gmatch("[^\n]+") do
    if not printed_files[rows.path(line)] then
      write(line .. "\n")
    end
  end
end

local function print_rows()
  local print_text = next(printed_files) and print_fresh_rows or write
  local texts, manifest = search.texts(directory, sections, printed_segments)
  vim.iter(texts):each(print_text)
  io.stdout:flush()
  return manifest
end

local function remember_printed(manifest)
  for _, segment in ipairs(manifest.segments) do
    printed_segments[segment.id] = true
  end
  for path in pairs(manifests.read_files(directory, manifest)) do
    printed_files[path] = true
  end
end

local function print_while_it_grows()
  local shown, silent_since_ms = nil, vim.uv.now()
  vim.wait(longest_build_ms, function()
    local manifest = manifests.read(directory)
    if manifest and manifest ~= shown then
      shown = print_rows()
      remember_printed(shown)
    end
    if lock.is_held(directory) then
      silent_since_ms = vim.uv.now()
    end
    return manifest and manifest.complete or vim.uv.now() - silent_since_ms > longest_silence_ms
  end, poll_ms)
end

if follows then
  print_while_it_grows()
else
  print_rows()
end
